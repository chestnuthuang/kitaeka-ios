import Foundation
import SwiftData
import Testing
@testable import Kitaeka

/// A parse of「平日 30 分鐘，週末 60 分鐘，週三休息」with cardio required every training day.
func parsedFixture(ambiguities: [ParsedConstraints.Ambiguity] = [], health: Bool = false, cardio: CardioMode? = .required) -> ParsedConstraints {
    ParsedConstraints(
        schemaVersion: 1,
        weekdayTimeLimitMinutes: ["1": 30, "2": 30, "3": 30, "4": 30, "5": 30, "6": 60, "7": 60],
        requiredRestDays: [3], cardioMode: cardio, cardioFrequency: cardio == nil ? nil : .every,
        excludedExerciseIDs: [], excludedEquipmentIDs: [], excludedTags: [], goals: [.habit],
        ambiguities: ambiguities, healthConcernDetected: health, unsupportedRequests: []
    )
}

struct StrictSchemaTests {
    /// Strict mode needs every object closed and every property required (SPEC §8.2).
    private func checkStrict(_ node: Any, path: String = "$") {
        if let object = node as? [String: Any] {
            if object["type"] as? String == "object" {
                let properties = object["properties"] as? [String: Any] ?? [:]
                #expect(object["additionalProperties"] as? Bool == false, "\(path)")
                #expect(Set(object["required"] as? [String] ?? []) == Set(properties.keys), "\(path)")
            }
            for (key, value) in object { checkStrict(value, path: "\(path).\(key)") }
        } else if let array = node as? [Any] {
            for (index, value) in array.enumerated() { checkStrict(value, path: "\(path)[\(index)]") }
        }
    }

    @Test func schemasAreStrict() throws {
        let parse = ParsedConstraints.schema(knownExerciseIDs: ["a", "b"], equipmentIDs: ["dumbbell"])
        let template = WeeklyTemplate.schema(exerciseIDs: ["a", "b"])
        for schema in [parse, template] {
            checkStrict(try JSONSerialization.jsonObject(with: StrictSchema.data(schema)))
        }
    }

    @Test func templateSchemaOnlyAllowsTheAllowlist() throws {
        let schema = try #require(try JSONSerialization.jsonObject(with: StrictSchema.data(WeeklyTemplate.schema(exerciseIDs: ["plank", "push_up"]))) as? [String: Any])
        let days = try #require((schema["properties"] as? [String: Any])?["days"] as? [String: Any])
        let day = try #require(days["items"] as? [String: Any])
        let items = try #require((day["properties"] as? [String: Any])?["items"] as? [String: Any])
        let item = try #require(items["items"] as? [String: Any])
        let exerciseID = try #require((item["properties"] as? [String: Any])?["exerciseID"] as? [String: Any])
        #expect(exerciseID["enum"] as? [String] == ["plank", "push_up"])
    }

    @Test func parsedConstraintsDecodeIncludingNulls() throws {
        let json = #"""
        {"schemaVersion": 1, "weekdayTimeLimitMinutes": {"1": 30, "2": 30, "3": 0, "4": 30, "5": 30, "6": 60, "7": 60},
         "requiredRestDays": [3], "cardioMode": null, "cardioFrequency": null, "excludedExerciseIDs": [],
         "excludedEquipmentIDs": ["treadmill"], "excludedTags": [], "goals": ["habit"],
         "ambiguities": [{"question": "「不做跑步」是指整台跑步機都不用嗎？", "options": ["整台排除", "可以快走"]}],
         "healthConcernDetected": false, "unsupportedRequests": []}
        """#
        let parsed = try JSONDecoder().decode(ParsedConstraints.self, from: Data(json.utf8))
        #expect(parsed.cardioMode == nil)
        #expect(parsed.weekdayMinutes == [30, 30, 0, 30, 30, 60, 60])
        #expect(parsed.needsAnswers)
        #expect(parsed.ambiguities.first?.options == ["整台排除", "可以快走"])
    }
}

struct PlanGenerationTests {
    private let seed = try! SeedImporter.loadBundled().exercises.items
    private let allEquipment = Set(try! SeedImporter.loadBundled().equipment.items.map(\.id))

    @Test func snapshotUsesConfirmedAnswers() {
        var parsed = parsedFixture(cardio: nil)
        parsed.weekdayTimeLimitMinutes["3"] = 45
        parsed.goals = []
        let snapshot = PlanGeneration.snapshot(
            parsed, monthKey: "2026-12", rawText: "x", cardioMode: .none, cardioFrequency: .every,
            professionalRestrictions: "", fallbackGoals: [.strength]
        )
        #expect(snapshot.weekdayTimeLimits == [30, 30, 0, 30, 30, 60, 60])
        #expect(snapshot.cardioMode == CardioMode.none)
        #expect(snapshot.cardioFrequency == nil)
        #expect(snapshot.goals == [.strength])
    }

    @Test func allowlistKeepsOnlyReviewedAvailableAndAllowed() {
        var exercises = seed
        exercises[exercises.firstIndex { $0.id == "plank" }!].reviewStatus = .rejected
        exercises[exercises.firstIndex { $0.id == "crunch" }!].reviewStatus = .unverified
        var constraints = PlanFixtures.constraints
        constraints.excludedTags = [.impact]
        var equipment = allEquipment
        equipment.remove("leg_press_machine")
        let ids = Set(PlanGeneration.allowlist(exercises, equipment: equipment, constraints: constraints).map(\.id))
        #expect(!ids.contains("plank"))
        #expect(!ids.contains("crunch"))
        #expect(!ids.contains("leg_press"))
        #expect(!ids.contains("treadmill_run"))
        #expect(ids.contains("push_up"))
        #expect(PlanGeneration.feasibility(Array(seed), constraints: constraints) == nil)
    }

    @Test func noWarmupMeansNoPlan() {
        let onlyStrength = seed.filter { $0.category == .strength && !$0.allowedRoles.contains(.warmup) }
        #expect(PlanGeneration.feasibility(onlyStrength, constraints: PlanFixtures.constraints) == .noFeasibleExercises("缺暖身、收操、主項有氧"))
    }

    private func request() -> TemplateRequest {
        let policy = try! TrainingPolicy.loadBundled()
        return TemplateRequest(
            profile: ProfileSummary(experience: .beginner, goals: [.habit], defaultMinutes: 30), constraints: PlanFixtures.constraints,
            allowedExercises: seed.map(ExerciseSummary.init), policy: policy.level(for: .beginner), minWarmupMinutes: 5,
            minCooldownMinutes: 3, recentFeedback: "", correction: nil
        )
    }

    private func validation() throws -> PlanValidationContext {
        try PlanFixtures.context(requireReviewed: true)
    }

    private var broken: WeeklyTemplate {
        var template = PlanFixtures.week
        template.days.removeLast()
        return template
    }

    /// A stray intensity on a stretch is cleared instead of failing the whole week; missing values still fail.
    @Test func strayValuesAreClearedNotInvented() async throws {
        var template = PlanFixtures.week
        template.days[0].items[1].intensity = .light
        template.days[0].items[1].suggestedWeightKg = 20
        template.days[0].items[0].reps = 10
        let client = MockAIPlannerClient(parsed: parsedFixture(), templates: [template])
        let result = try await PlanGeneration.generate(client: client, request: request(), validation: validation())
        #expect(result == PlanFixtures.week)
        #expect(client.calls.templateRequests.count == 1)

        // Warm-up cardio without an intensity becomes light; main cardio without one still fails.
        var warmup = PlanFixtures.week
        warmup.days[0].items[0].intensity = nil
        let filled = try await PlanGeneration.generate(client: MockAIPlannerClient(parsed: parsedFixture(), templates: [warmup]), request: request(), validation: validation())
        #expect(filled.days[0].items[0].intensity == .light)

        var missing = PlanFixtures.week
        missing.days[0].items[4].intensity = nil
        let failing = MockAIPlannerClient(parsed: parsedFixture(), templates: [missing])
        await #expect(throws: PlanGenerationError.self) {
            try await PlanGeneration.generate(client: failing, request: request(), validation: validation())
        }
    }

    @Test func limitsTextListsTrainingDays() {
        var constraints = PlanFixtures.constraints
        #expect(PlanScreen.limitsText(constraints) == "平日 30 分・週末 60 分・週三休")
        constraints.weekdayTimeLimits = [0, 0, 0, 0, 60, 60, 60]
        constraints.requiredRestDays = [1, 2, 3, 4]
        #expect(PlanScreen.limitsText(constraints) == "週五、六、日 60 分・週一、二、三、四休")
    }

    @Test func validFirstTryIsUsed() async throws {
        let client = MockAIPlannerClient(parsed: parsedFixture(), templates: [PlanFixtures.week])
        let template = try await PlanGeneration.generate(client: client, request: request(), validation: validation())
        #expect(template == PlanFixtures.week)
        #expect(client.calls.templateRequests.count == 1)
    }

    /// SPEC §8.3 step 5: one correction with the errors attached.
    @Test func oneCorrectionWithTheErrors() async throws {
        let client = MockAIPlannerClient(parsed: parsedFixture(), templates: [broken, PlanFixtures.week])
        let template = try await PlanGeneration.generate(client: client, request: request(), validation: validation())
        #expect(template == PlanFixtures.week)
        #expect(client.calls.templateRequests.count == 2)
        let correction = try #require(client.calls.templateRequests[1].correction)
        #expect(correction.errors == [PlanValidationError.missingWeekday(7).message])
    }

    @Test func stillInvalidAfterCorrectionIsRejected() async throws {
        let client = MockAIPlannerClient(parsed: parsedFixture(), templates: [broken])
        await #expect(throws: PlanGenerationError.invalidAfterCorrection([PlanValidationError.missingWeekday(7).message])) {
            try await PlanGeneration.generate(client: client, request: request(), validation: validation())
        }
        #expect(client.calls.templateRequests.count == 2)
    }
}

@MainActor
@Suite(.serialized)
struct OpenAIPlannerClientTests {
    private let seed = try! SeedImporter.loadBundled()
    private let network = FakeNetwork()

    private func reply(_ object: some Encodable) throws -> Data {
        let text = String(decoding: try JSONEncoder().encode(object), as: UTF8.self)
        let envelope: [String: Any] = [
            "status": "completed", "model": "gpt-5.6-luna",
            "output": [["type": "message", "content": [["type": "output_text", "text": text]]]],
            "usage": ["input_tokens": 100, "output_tokens": 50],
        ]
        return try JSONSerialization.data(withJSONObject: envelope)
    }

    final class Usage: @unchecked Sendable {
        var records: [(TokenUsage, AIUsageRecord.Purpose)] = []
    }

    private func planner(_ usage: Usage) -> OpenAIPlannerClient {
        OpenAIPlannerClient(client: OpenAIClient(apiKey: "sk-test-planner", model: "gpt-5.6-luna", session: network.session)) { tokens, _, purpose in
            usage.records.append((tokens, purpose))
        }
    }

    private var body: [String: Any] {
        (try? JSONSerialization.jsonObject(with: network.lastBody) as? [String: Any]) ?? [:]
    }

    @Test func parseSendsTextAndSchemaButNoBodyData() async throws {
        let usage = Usage()
        let data = try reply(parsedFixture())
        network.handler = { _, _ in (200, data) }
        let parsed = try await planner(usage).parseConstraints(ParseRequest(
            rawText: "平日 30 分鐘，週三休息", profile: ProfileSummary(experience: .beginner, goals: [], defaultMinutes: 30),
            exercises: seed.exercises.items.map(ExerciseSummary.init), equipment: seed.equipment.items,
            clarifications: [Clarification(question: "Q", answer: "A")]
        ))
        #expect(parsed == parsedFixture())
        #expect(body["store"] as? Bool == false)
        let format = ((body["text"] as? [String: Any])?["format"]) as? [String: Any]
        #expect(format?["name"] as? String == "monthly_constraints")
        let input = try #require(body["input"] as? String)
        #expect(input.contains("平日 30 分鐘"))
        #expect(input.contains("\"answer\":\"A\""))
        // No body data: the profile carries only experience, goals and default minutes.
        #expect(!input.contains("weightKg"))
        let sent = try #require(try JSONSerialization.jsonObject(with: Data(input.utf8)) as? [String: Any])
        #expect(Set((sent["profile"] as? [String: Any])?.keys.map { $0 } ?? []) == ["experience", "goals", "defaultMinutes", "preferredWeekdays"])
        #expect(usage.records.map(\.1) == [.parseConstraints])
    }

    @Test func generateLimitsIDsAndSendsCorrection() async throws {
        let usage = Usage()
        let data = try reply(PlanFixtures.week)
        network.handler = { _, _ in (200, data) }
        let policy = try TrainingPolicy.loadBundled()
        let allowed = seed.exercises.items.prefix(5).map(ExerciseSummary.init)
        var request = TemplateRequest(
            profile: ProfileSummary(experience: .beginner, goals: [.habit], defaultMinutes: 30), constraints: PlanFixtures.constraints,
            allowedExercises: Array(allowed), policy: policy.level(for: .beginner), minWarmupMinutes: 5, minCooldownMinutes: 3,
            recentFeedback: "", correction: nil
        )
        request.correction = (PlanFixtures.week, ["缺少週7"])
        let template = try await planner(usage).generateWeeklyTemplate(request)
        #expect(template == PlanFixtures.week)
        let format = try #require(((body["text"] as? [String: Any])?["format"]) as? [String: Any])
        #expect(format["strict"] as? Bool == true)
        let input = try #require(body["input"] as? String)
        #expect(input.contains("缺少週7"))
        #expect(input.contains("previousAttempt"))
        #expect(usage.records.map(\.1) == [.generateTemplate])
    }
}

@MainActor
struct PlanGenerationModelTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    /// 2026-12-07 09:00 Taipei; more than a week before month end.
    private let now = Date(timeIntervalSince1970: 1_796_605_200)

    init() throws {
        container = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: container.mainContext)
        _ = try GymStore.defaultGym(in: container.mainContext, now: now)
    }

    private func model(_ client: MockAIPlannerClient) -> PlanGenerationModel {
        let model = PlanGenerationModel(context: context, makeClient: { client }, now: { [now] in now })
        model.rawText = "平日 30 分鐘，週末 60 分鐘，週三休息"
        return model
    }

    @Test func fullFlowActivatesARealPlan() async throws {
        let model = model(MockAIPlannerClient(parsed: parsedFixture(), templates: [PlanFixtures.week]))
        model.month = LocalDate("2026-12-01")!
        model.parse()
        await model.task?.value
        #expect(model.step == .confirm)
        #expect(model.cardioMode == .required)
        #expect(model.canGenerate)

        model.generate()
        await model.task?.value
        #expect(model.step == .preview, "\(model.errorMessage ?? "")")
        #expect(model.alternatives["chest_press"]?.isEmpty == false)

        model.activate()
        #expect(model.step == .done)
        let plan = try #require(try context.fetch(FetchDescriptor<WorkoutPlan>()).first)
        #expect(!plan.isDemo)
        #expect(plan.status == .active)
        #expect(plan.effectiveFrom == model.effectiveFrom.string)
        #expect(try context.fetch(FetchDescriptor<MonthlyConstraints>()).map(\.rawText) == ["平日 30 分鐘，週末 60 分鐘，週三休息"])
    }

    @Test func cardioMustBeAnsweredFirstTime() async throws {
        let model = model(MockAIPlannerClient(parsed: parsedFixture(cardio: nil), templates: [PlanFixtures.week]))
        model.parse()
        await model.task?.value
        #expect(model.cardioMode == nil)
        #expect(!model.canGenerate)
        model.cardioMode = .required
        #expect(!model.canGenerate)
        model.cardioFrequency = .twice
        #expect(model.canGenerate)
    }

    @Test func ambiguitiesBlockUntilAnswered() async throws {
        let ambiguity = ParsedConstraints.Ambiguity(question: "「不做跑步」是指整台跑步機都不用嗎？", options: ["整台排除", "可以快走"])
        let model = model(MockAIPlannerClient(parsed: parsedFixture(ambiguities: [ambiguity]), templates: [PlanFixtures.week]))
        model.parse()
        await model.task?.value
        #expect(!model.canGenerate)
        model.answers[0] = "可以快走"
        model.answerAmbiguities()
        await model.task?.value
        #expect(model.clarifications == [Clarification(question: ambiguity.question, answer: "可以快走")])
    }

    /// SPEC §8.7: a health concern without professional restrictions blocks generation.
    @Test func healthConcernNeedsProfessionalRestrictions() async throws {
        let model = model(MockAIPlannerClient(parsed: parsedFixture(health: true), templates: [PlanFixtures.week]))
        model.parse()
        await model.task?.value
        #expect(model.healthConcern)
        #expect(!model.canGenerate)
        model.professionalRestrictions = "醫師說可以做輕度重訓，避免跳躍"
        #expect(model.canGenerate)
    }

    @Test func dismissingAMistakenHealthFlagParsesAgainWithTheAnswer() async throws {
        let model = model(MockAIPlannerClient(parsed: parsedFixture(health: true), templates: [PlanFixtures.week]))
        model.parse()
        await model.task?.value
        model.dismissHealthConcern()
        await model.task?.value
        #expect(model.clarifications.map(\.question) == [PlanGenerationModel.healthQuestion])
        #expect(model.displayName("treadmill_run") == "跑步機跑步")
        #expect(model.displayName("treadmill") == "跑步機")
    }

    @Test func failureKeepsTheCurrentPlan() async throws {
        try DemoPlan.activate(in: context, now: now, timeZone: .current)
        var broken = PlanFixtures.week
        broken.days.removeLast()
        let model = model(MockAIPlannerClient(parsed: parsedFixture(), templates: [broken]))
        model.parse()
        await model.task?.value
        model.generate()
        await model.task?.value
        #expect(model.step == .confirm)
        #expect(model.errorMessage?.contains("修正後仍不符合規則") == true)
        #expect(model.errorMessage?.contains("缺少週7") == true)
        let plans = try context.fetch(FetchDescriptor<WorkoutPlan>())
        #expect(plans.count == 1)
        #expect(plans.first?.isDemo == true)
        #expect(plans.first?.status == .active)
    }

    @Test func missingKeyAsksForOne() async throws {
        let model = PlanGenerationModel(context: context, makeClient: { throw OpenAIError.missingKey }, now: { [now] in now })
        model.rawText = "平日 30 分鐘"
        model.parse()
        await model.task?.value
        #expect(model.step == .text)
        #expect(model.errorMessage == OpenAIError.missingKey.localizedDescription)
    }
}
