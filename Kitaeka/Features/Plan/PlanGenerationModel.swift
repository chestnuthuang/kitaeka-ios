import Foundation
import Observation
import SwiftData

/// Writes token usage from the planner, which runs off the main actor.
@MainActor
final class UsageRecorder: Sendable {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func record(_ usage: TokenUsage, model: String, purpose: AIUsageRecord.Purpose) {
        AIUsageLog.record(usage, model: model, purpose: purpose, in: context, now: .now)
    }
}

/// The steps of generating a month (SPEC §5.3 生成流程). The current plan stays in force until the new one is
/// confirmed; any failure keeps it (SPEC §11).
@MainActor
@Observable
final class PlanGenerationModel {
    enum Step: Equatable {
        case text, working(String), confirm, preview, done
    }

    var step: Step = .text
    var rawText = ""
    /// First day of the month being planned.
    var month: LocalDate
    var clarifications: [Clarification] = []
    var parsed: ParsedConstraints?
    /// One answer per open ambiguity.
    var answers: [String] = []
    var cardioMode: CardioMode?
    var cardioFrequency: CardioFrequency?
    var professionalRestrictions = ""
    var template: WeeklyTemplate?
    var snapshot: ConstraintsSnapshot?
    var alternatives: [String: [String]] = [:]
    var errorMessage: String?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let makeClient: @MainActor () throws -> any AIPlannerClient
    @ObservationIgnored private let now: () -> Date
    /// The running step, so callers (and tests) can wait for it.
    @ObservationIgnored private(set) var task: Task<Void, Never>?

    init(context: ModelContext, makeClient: @escaping @MainActor () throws -> any AIPlannerClient, now: @escaping () -> Date = Date.init) {
        self.context = context
        self.makeClient = makeClient
        self.now = now
        let today = LocalDate(now(), in: .current)
        // In the last week of a month the next month is the likelier target.
        month = today.days(to: today.lastOfMonth) < 7 ? today.lastOfMonth.adding(days: 1) : today.firstOfMonth
        let previous = try? context.fetch(FetchDescriptor<MonthlyConstraints>(sortBy: [SortDescriptor(\.confirmedAt, order: .reverse)])).first
        rawText = previous?.rawText ?? ""
    }

    /// The real client with the stored key and model; no key means asking for one, never a silent mock.
    static func openAIClient(context: ModelContext) throws -> any AIPlannerClient {
        guard let key = try APIKeyStore.key().get(), !key.isEmpty else { throw OpenAIError.missingKey }
        let recorder = UsageRecorder(context: context)
        return OpenAIPlannerClient(client: OpenAIClient(apiKey: key, model: AISettings.model)) { usage, model, purpose in
            await recorder.record(usage, model: model, purpose: purpose)
        }
    }

    var today: LocalDate { LocalDate(now(), in: .current) }

    var monthChoices: [LocalDate] {
        let current = today.firstOfMonth
        return today.days(to: today.lastOfMonth) < 7 ? [current, today.lastOfMonth.adding(days: 1)] : [current]
    }

    var profile: UserProfile? {
        try? context.fetch(FetchDescriptor<UserProfile>()).first
    }

    var defaultGym: GymProfile? {
        try? GymStore.defaultGym(in: context, now: now())
    }

    private var exercises: [ExerciseRecord] {
        (try? context.fetch(FetchDescriptor<Exercise>()).map(\.record)) ?? []
    }

    private var profileSummary: ProfileSummary {
        ProfileSummary(
            experience: profile?.experience ?? .beginner, goals: profile?.goals ?? [],
            preferredWeekdays: profile?.preferredWeekdays ?? [], defaultMinutes: profile?.defaultMinutes ?? 30
        )
    }

    /// The health gate of SPEC §8.7: a stated concern needs restrictions from a professional.
    var healthConcern: Bool {
        parsed?.healthConcernDetected == true || profile?.hasHealthConcern == true
    }

    var canGenerate: Bool {
        guard let parsed, !parsed.needsAnswers, let cardioMode else { return false }
        if cardioMode != .none, cardioFrequency == nil { return false }
        if healthConcern, professionalRestrictions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return true
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    // MARK: Parse

    func parse() {
        run("解析中…", back: .text) { [self] in
            let client = try makeClient()
            let equipment = try context.fetch(FetchDescriptor<Equipment>()).map(\.record)
            let result = try await client.parseConstraints(ParseRequest(
                rawText: rawText, profile: profileSummary, exercises: exercises.map(ExerciseSummary.init),
                equipment: equipment, clarifications: clarifications
            ))
            parsed = result
            answers = Array(repeating: "", count: result.ambiguities.count)
            prefillCardio(from: result)
            if professionalRestrictions.isEmpty { professionalRestrictions = profile?.professionalClearanceNote ?? "" }
            step = .confirm
        }
    }

    /// The text's own answer first, then last month's; the first month asks with nothing chosen (SPEC §7.2).
    private func prefillCardio(from parsed: ParsedConstraints) {
        if let mode = parsed.cardioMode {
            cardioMode = mode
            cardioFrequency = parsed.cardioFrequency ?? cardioFrequency
        } else if cardioMode == nil, let previous = try? context.fetch(FetchDescriptor<MonthlyConstraints>(sortBy: [SortDescriptor(\.confirmedAt, order: .reverse)])).first {
            cardioMode = previous.cardioMode
            cardioFrequency = previous.cardioFrequency
        }
    }

    /// The user says the text describes no injury or illness; parsed again with that stated (SPEC §8.4).
    /// A concern ticked in the profile stays until changed there.
    func dismissHealthConcern() {
        clarifications.append(Clarification(question: Self.healthQuestion, answer: "沒有。文字只是一般描述，沒有傷病、手術或醫療限制。"))
        parse()
    }

    static let healthQuestion = "文字有提到傷病、手術或醫療限制嗎？"

    /// Names for exercise and equipment IDs, for showing exclusions.
    func displayName(_ id: String) -> String {
        if let exercise = exercises.first(where: { $0.id == id }) { return exercise.nameZh }
        let equipment = (try? context.fetch(FetchDescriptor<Equipment>(predicate: #Predicate { $0.id == id })).first)
        return equipment?.nameZh ?? id
    }

    /// Adds the answers to the text's context and parses again.
    func answerAmbiguities() {
        guard let parsed else { return }
        for (ambiguity, answer) in zip(parsed.ambiguities, answers) where !answer.trimmingCharacters(in: .whitespaces).isEmpty {
            clarifications.append(Clarification(question: ambiguity.question, answer: answer))
        }
        parse()
    }

    // MARK: Generate

    func generate() {
        guard canGenerate, let parsed, let cardioMode else {
            errorMessage = PlanGenerationError.unanswered.localizedDescription
            return
        }
        run("生成課表中…", back: .confirm) { [self] in
            let snapshot = PlanGeneration.snapshot(
                parsed, monthKey: month.monthKey, rawText: rawText, cardioMode: cardioMode, cardioFrequency: cardioFrequency,
                professionalRestrictions: professionalRestrictions.trimmingCharacters(in: .whitespacesAndNewlines),
                fallbackGoals: profile?.goals ?? []
            )
            let policy = try TrainingPolicy.loadBundled()
            let experience = profile?.experience ?? .beginner
            guard let gym = defaultGym else { throw PlanGenerationError.noFeasibleExercises("沒有訓練地點") }
            let allowed = PlanGeneration.allowlist(exercises, equipment: GymStore.location(gym).equipment, constraints: snapshot)
            if let problem = PlanGeneration.feasibility(allowed, constraints: snapshot) { throw problem }

            let request = TemplateRequest(
                profile: profileSummary, constraints: snapshot, allowedExercises: allowed.map(ExerciseSummary.init),
                policy: policy.level(for: experience), minWarmupMinutes: policy.minWarmupMinutes,
                minCooldownMinutes: policy.minCooldownMinutes, recentFeedback: recentFeedback, correction: nil
            )
            let validation = PlanValidationContext(
                exercises: Dictionary(uniqueKeysWithValues: allowed.map { ($0.id, $0) }),
                availableEquipmentIDs: Set(gym.availableEquipmentIDs), constraints: snapshot, experience: experience,
                policy: policy, requireReviewed: true, hasWeightHistory: false
            )
            let template = try await PlanGeneration.generate(client: makeClient(), request: request, validation: validation)
            self.snapshot = snapshot
            self.template = template
            alternatives = DemoPlan.alternatives(for: template, exercises: exercises, filter: ExerciseFilter(constraints: snapshot, requireReviewed: true))
            step = .preview
        }
    }

    private var recentFeedback: String {
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? []
        return FeedbackSummary.text(sessions.filter { $0.endedAt != nil }.map(\.feedback))
    }

    // MARK: Activate

    /// The first planned date: today (or tomorrow once trained) for this month, the 1st for next month.
    var effectiveFrom: LocalDate {
        guard month.monthKey == today.monthKey else { return month.firstOfMonth }
        let todayString = today.string
        let trained = ((try? context.fetchCount(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.localDate == todayString }))) ?? 0) > 0
        return CalendarPlanner.effectiveFrom(today: today, todayHasSession: trained)
    }

    /// One save: the month's constraints and the new plan version; older versions are archived (SPEC §8.3 step 8).
    func activate() {
        guard let template, let snapshot else { return }
        do {
            context.insert(MonthlyConstraints(snapshot: snapshot, confirmedAt: now()))
            try CalendarPlanner.activate(
                template, constraints: snapshot, effectiveFrom: effectiveFrom, timeZoneID: TimeZone.current.identifier,
                policyVersion: try TrainingPolicy.loadBundled().policyVersion, isDemo: false, alternatives: alternatives,
                in: context, now: now()
            )
            if let profile, profile.goals != snapshot.goals {
                profile.goals = snapshot.goals
                try context.save()
            }
            step = .done
        } catch {
            context.rollback()
            errorMessage = "啟用失敗，原本的課表沒有改變：\(error.localizedDescription)"
        }
    }

    // MARK: Running

    /// Validator messages name exercises by ID (the planner needs them); people read the Chinese names.
    private func readable(_ message: String) -> String {
        exercises.sorted { $0.id.count > $1.id.count }.reduce(message) { $0.replacingOccurrences(of: $1.id, with: $1.nameZh) }
    }

    /// Runs a step; cancelling or failing goes back to `back` with the reason (SPEC §11).
    private func run(_ message: String, back: Step, _ work: @escaping @MainActor () async throws -> Void) {
        errorMessage = nil
        step = .working(message)
        task = Task {
            do {
                try await work()
            } catch is CancellationError {
                step = back
            } catch {
                errorMessage = readable(error.localizedDescription)
                step = back
            }
            task = nil
        }
    }
}
