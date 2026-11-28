import Foundation

/// What the planner may know about the user: no name, contact details, weight or history detail (SPEC §11).
struct ProfileSummary: Codable, Hashable, Sendable {
    var experience: Experience
    var goals: [Goal]
    /// Usual training days; days the text does not mention are rest unless listed here (empty means any day).
    var preferredWeekdays: [ISOWeekday] = []
    /// Minutes for days the text does not mention.
    var defaultMinutes: Int
}

/// An exercise as described to the planner.
struct ExerciseSummary: Codable, Hashable, Sendable {
    var id: String
    var nameZh: String
    var nameEn: String
    var category: ExerciseCategory
    var movementPattern: MovementPattern
    var primaryMuscles: [Muscle]
    var trackingMode: TrackingMode
    var isPerSide: Bool
    var allowedRoles: [ExerciseRole]
    var restrictionTags: [RestrictionTag]
    var equipmentIDs: [String]

    init(_ record: ExerciseRecord) {
        id = record.id
        nameZh = record.nameZh
        nameEn = record.nameEn
        category = record.category
        movementPattern = record.movementPattern
        primaryMuscles = record.primaryMuscles
        trackingMode = record.trackingMode
        isPerSide = record.isPerSide
        allowedRoles = record.allowedRoles
        restrictionTags = record.restrictionTags
        equipmentIDs = record.equipmentIDs
    }
}

struct ParseRequest: Sendable {
    var rawText: String
    var profile: ProfileSummary
    /// Every exercise and equipment the text may refer to when excluding something.
    var exercises: [ExerciseSummary]
    var equipment: [EquipmentRecord]
    /// Earlier questions and the user's answers.
    var clarifications: [Clarification]
}

struct Clarification: Codable, Hashable, Sendable {
    var question: String
    var answer: String
}

/// Input of `generateWeeklyTemplate` (SPEC §8.3 step 3).
struct TemplateRequest: Sendable {
    var profile: ProfileSummary
    var constraints: ConstraintsSnapshot
    var allowedExercises: [ExerciseSummary]
    var policy: TrainingPolicy.Level
    var minWarmupMinutes: Int
    var minCooldownMinutes: Int
    var recentFeedback: String
    /// The previous attempt and why it failed, for the one correction (SPEC §8.3 step 5).
    var correction: (template: WeeklyTemplate, errors: [String])?
}

/// The planner (SPEC §8.2). The LLM reads text and proposes a week; Swift checks everything it returns.
protocol AIPlannerClient: Sendable {
    func parseConstraints(_ request: ParseRequest) async throws -> ParsedConstraints
    func generateWeeklyTemplate(_ request: TemplateRequest) async throws -> WeeklyTemplate
}

/// Canned answers for tests and previews; never used in place of the real planner (SPEC §11).
struct MockAIPlannerClient: AIPlannerClient {
    var parsed: ParsedConstraints
    /// Returned in order, one per call; the last repeats.
    var templates: [WeeklyTemplate]
    var calls = Counter()

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var templateRequests: [TemplateRequest] = []

        func next(_ request: TemplateRequest) -> Int {
            lock.lock()
            defer { lock.unlock() }
            templateRequests.append(request)
            value += 1
            return value - 1
        }
    }

    func parseConstraints(_ request: ParseRequest) async throws -> ParsedConstraints {
        parsed
    }

    func generateWeeklyTemplate(_ request: TemplateRequest) async throws -> WeeklyTemplate {
        templates[min(calls.next(request), templates.count - 1)]
    }
}

enum PlanGenerationError: LocalizedError, Equatable {
    case noFeasibleExercises(String)
    case healthConcernNeedsClearance
    case unanswered
    case invalidAfterCorrection([String])

    var errorDescription: String? {
        switch self {
        case .noFeasibleExercises(let what): "可用的動作不夠排課表：\(what)。請檢查常用地點的器材、本月排除的項目，或動作的檢核狀態。"
        case .healthConcernNeedsClearance: "提到了身體狀況。請先填寫專業人員給的限制，沒有的話無法生成課表（SPEC §8.7）。"
        case .unanswered: "還有問題沒回答，回答後才能生成。"
        case .invalidAfterCorrection(let errors): "AI 排出的課表修正後仍不符合規則，這次不採用：\n" + errors.prefix(6).joined(separator: "\n")
        }
    }
}

/// Builds what is sent to the planner and checks what comes back (SPEC §8.3).
enum PlanGeneration {
    /// Exercises the plan may use: reviewed, not rejected, possible at the location and inside every hard limit.
    static func allowlist(_ exercises: [ExerciseRecord], equipment: Set<String>, constraints: ConstraintsSnapshot) -> [ExerciseRecord] {
        let filter = ExerciseFilter(constraints: constraints, requireReviewed: true)
        return exercises
            .filter { filter.allows($0) && AlternativeFinder.isAvailable($0, equipment: equipment) }
            .sorted { $0.id < $1.id }
    }

    /// A plan needs a warm-up, a main item and a cool-down, and main cardio when it is required.
    static func feasibility(_ allowlist: [ExerciseRecord], constraints: ConstraintsSnapshot) -> PlanGenerationError? {
        var missing: [String] = []
        if !allowlist.contains(where: { $0.allowedRoles.contains(.warmup) }) { missing.append("暖身") }
        if !allowlist.contains(where: { $0.allowedRoles.contains(.cooldown) }) { missing.append("收操") }
        if !allowlist.contains(where: { $0.allowedRoles.contains(.main) && $0.category == .strength }) { missing.append("重訓主項") }
        if constraints.cardioMode == .required, !allowlist.contains(where: { $0.allowedRoles.contains(.main) && $0.category == .cardio }) {
            missing.append("主項有氧")
        }
        return missing.isEmpty ? nil : .noFeasibleExercises("缺" + missing.joined(separator: "、"))
    }

    /// The confirmed month; answers given on the confirm screen win over the parse.
    static func snapshot(
        _ parsed: ParsedConstraints,
        monthKey: String,
        rawText: String,
        cardioMode: CardioMode,
        cardioFrequency: CardioFrequency?,
        professionalRestrictions: String,
        fallbackGoals: [Goal]
    ) -> ConstraintsSnapshot {
        var minutes = parsed.weekdayMinutes
        for day in parsed.requiredRestDays where (1...7).contains(day) { minutes[day - 1] = 0 }
        return ConstraintsSnapshot(
            monthKey: monthKey,
            rawText: rawText,
            goals: parsed.goals.isEmpty ? fallbackGoals : parsed.goals,
            weekdayTimeLimits: minutes,
            excludedExerciseIDs: parsed.excludedExerciseIDs,
            excludedEquipmentIDs: parsed.excludedEquipmentIDs,
            excludedTags: parsed.excludedTags,
            requiredRestDays: parsed.requiredRestDays.sorted(),
            cardioMode: cardioMode,
            cardioFrequency: cardioMode == .none ? nil : cardioFrequency,
            professionalRestrictions: professionalRestrictions
        )
    }

    /// Clears values a field should not have, e.g. an intensity on a stretch or reps on a timed item, and drops
    /// suggested weights (there is no weight history to base them on). The only value it fills is「light」for
    /// warm-up or cool-down cardio left without an intensity, which is the gentlest choice. Main items are never
    /// filled in, so a missing main-cardio intensity still fails validation.
    static func normalized(_ template: WeeklyTemplate, exercises: [String: ExerciseRecord]) -> WeeklyTemplate {
        var template = template
        for dayIndex in template.days.indices {
            for itemIndex in template.days[dayIndex].items.indices {
                var item = template.days[dayIndex].items[itemIndex]
                if exercises[item.exerciseID]?.category != .cardio {
                    item.intensity = nil
                } else if item.intensity == nil, item.role != .main {
                    item.intensity = .light
                }
                switch item.trackingMode {
                case .time:
                    item.reps = nil
                    item.estimatedRepSeconds = nil
                case .reps:
                    item.durationSeconds = nil
                }
                item.suggestedWeightKg = nil
                template.days[dayIndex].items[itemIndex] = item
            }
        }
        return template
    }

    /// Asks for a week, validates it, and asks for one correction with the errors if needed. Never relaxes the
    /// rules to make a template pass.
    static func generate(
        client: any AIPlannerClient,
        request: TemplateRequest,
        validation: PlanValidationContext
    ) async throws -> WeeklyTemplate {
        let first = normalized(try await client.generateWeeklyTemplate(request), exercises: validation.exercises)
        let firstErrors = PlanValidator.validate(first, context: validation)
        if firstErrors.isEmpty { return first }

        try Task.checkCancellation()
        var retry = request
        retry.correction = (first, firstErrors.map(\.message))
        let second = normalized(try await client.generateWeeklyTemplate(retry), exercises: validation.exercises)
        let secondErrors = PlanValidator.validate(second, context: validation)
        if secondErrors.isEmpty { return second }
        throw PlanGenerationError.invalidAfterCorrection(secondErrors.map(\.message))
    }
}
