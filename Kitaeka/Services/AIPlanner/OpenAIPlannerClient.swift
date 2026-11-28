import Foundation

/// The planner over the OpenAI Responses API with strict JSON Schema output (SPEC §8.2). Prompts carry no name,
/// contact details or body measurements. Every call's tokens go to `recordUsage`.
struct OpenAIPlannerClient: AIPlannerClient {
    let client: OpenAIClient
    let recordUsage: @Sendable (TokenUsage, String, AIUsageRecord.Purpose) async -> Void

    /// Set here and tuned after real use (SPEC §8.2).
    static let parseEffort = "low"
    static let generateEffort = "medium"

    func parseConstraints(_ request: ParseRequest) async throws -> ParsedConstraints {
        let schema = ParsedConstraints.schema(knownExerciseIDs: request.exercises.map(\.id), equipmentIDs: request.equipment.map(\.id))
        let input = try Self.json([
            "text": request.rawText,
            "clarifications": request.clarifications.map { ["question": $0.question, "answer": $0.answer] },
            "profile": [
                "experience": request.profile.experience.rawValue,
                "goals": request.profile.goals.map(\.rawValue),
                "defaultMinutes": request.profile.defaultMinutes,
                "preferredWeekdays": request.profile.preferredWeekdays,
            ],
            "exercises": request.exercises.map { ["id": $0.id, "zh": $0.nameZh, "en": $0.nameEn, "tags": $0.restrictionTags.map(\.rawValue)] },
            "equipment": request.equipment.map { ["id": $0.id, "zh": $0.nameZh, "en": $0.nameEn] },
        ])
        let result = try await call(OpenAIRequest(
            instructions: Self.parseInstructions,
            input: input,
            schema: .init(name: "monthly_constraints", json: StrictSchema.data(schema)),
            maxOutputTokens: 3000,
            reasoningEffort: Self.parseEffort
        ), purpose: .parseConstraints)
        let parsed = try Self.decode(ParsedConstraints.self, from: result.text)
        guard parsed.schemaVersion == ParsedConstraints.supportedSchemaVersion else { throw OpenAIError.unreadable }
        return parsed
    }

    func generateWeeklyTemplate(_ request: TemplateRequest) async throws -> WeeklyTemplate {
        let schema = WeeklyTemplate.schema(exerciseIDs: request.allowedExercises.map(\.id))
        var payload: [String: Any] = [
            "profile": ["experience": request.profile.experience.rawValue, "goals": request.profile.goals.map(\.rawValue)],
            "constraints": try Self.object(request.constraints),
            "policy": try Self.object(request.policy),
            "minWarmupMinutes": request.minWarmupMinutes,
            "minCooldownMinutes": request.minCooldownMinutes,
            "recentFeedback": request.recentFeedback,
            "allowedExercises": try request.allowedExercises.map(Self.object),
        ]
        if let correction = request.correction {
            payload["previousAttempt"] = try Self.object(correction.template)
            payload["validationErrors"] = correction.errors
        }
        let result = try await call(OpenAIRequest(
            instructions: Self.generateInstructions,
            input: try Self.json(payload),
            schema: .init(name: "weekly_template", json: StrictSchema.data(schema)),
            maxOutputTokens: 12000,
            reasoningEffort: Self.generateEffort
        ), purpose: .generateTemplate)
        return try Self.decode(WeeklyTemplate.self, from: result.text)
    }

    /// Records tokens for incomplete replies too, since they are billed.
    private func call(_ request: OpenAIRequest, purpose: AIUsageRecord.Purpose) async throws -> OpenAIResult {
        do {
            let result = try await client.respond(request)
            await recordUsage(result.usage, result.model, purpose)
            return result
        } catch OpenAIError.incomplete(let reason, let usage) {
            if let usage { await recordUsage(usage, client.model, purpose) }
            throw OpenAIError.incomplete(reason: reason, usage: usage)
        }
    }

    // MARK: JSON

    private static func json(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }

    private static func object<Value: Encodable>(_ value: Value) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, from text: String) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: Data(text.utf8))
        } catch {
            throw OpenAIError.unreadable
        }
    }

    // MARK: Prompts

    static let parseInstructions = """
    You turn a person's own words about this month's training into structured constraints for a fitness app. \
    The text is usually Traditional Chinese (Taiwan). Output only the JSON object required by the schema.

    Rules:
    - weekdayTimeLimitMinutes: minutes available per ISO weekday ("1" = Monday … "7" = Sunday). For days the text does \
    not mention, use profile.defaultMinutes if the day is in profile.preferredWeekdays (or that list is empty), \
    otherwise 0. Use 0 for days that must be rest.
    - requiredRestDays: weekdays the text says to rest.
    - cardioMode / cardioFrequency: only when the text says it; otherwise null. "每天都要有氧" means required + every.
    - excludedExerciseIDs / excludedEquipmentIDs / excludedTags: only things the text clearly forbids, using the given ids \
    and tags. When the text forbids a kind of movement, exclude every exercise of that kind (for example "不要跑步" also \
    excludes jogging in place). Wishes about amount ("多排", "少排", "不要排太多", "新手上路") are NOT exclusions: \
    leave those exercises in; the planner reads the original text and adjusts the amount.
    - goals: only goals the text states; otherwise an empty array.
    - ambiguities: ask whenever the text can be read in more than one way that changes the plan, in Traditional Chinese, \
    with 2–3 short options. Example: "不做跑步" could mean avoiding the whole treadmill or only running (walking is fine). \
    Do not ask about things already answered in clarifications. Do not ask for anything else.
    - healthConcernDetected: true if the text mentions pain, injury, illness, pregnancy, surgery or medical advice. \
    Never guess what an injury can tolerate and never turn it into exclusions yourself. If a clarification answers     that the text describes no injury, illness or medical limit, set it to false.
    - unsupportedRequests: requests the app cannot do (for example diet plans, heart-rate zones), in Traditional Chinese.
    """

    static let generateInstructions = """
    You plan one repeating training week for a fitness app, using only the allowed exercises. Output only the JSON \
    object required by the schema. Swift validates the result; anything breaking a rule below is rejected.

    Week:
    - Exactly one entry for each weekday 1–7 (1 = Monday). Weekdays with 0 minutes or in requiredRestDays are rest days \
    with no items. At most policy.maxTrainingDaysPerWeek training days. Rest days: dayType "rest", title "休息".
    - Titles in Traditional Chinese (Taiwan), short, e.g. "上半身＋有氧".
    - Do not schedule the same primary muscle (strength items) on two consecutive days; Sunday and Monday count as consecutive.

    Each training day, in this order: warm-up, strength, main cardio, cool-down.
    - Warm-up items (role "warmup") totalling at least minWarmupMinutes; cool-down items (role "cooldown") at least \
    minCooldownMinutes. Use only exercises whose allowedRoles include that role.
    - trackingMode must equal the exercise's trackingMode. reps mode: reps and estimatedRepSeconds (3–4) set, \
    durationSeconds null. time mode: durationSeconds set, reps and estimatedRepSeconds null. isPerSide means reps or \
    seconds are per side.
    - Strength: sets within policy.setsPerExercise, reps within policy.repsPerSet, restSeconds within policy.restSeconds \
    when sets > 1. At most policy.maxMainExercisesPerDay main items (cardio included). Weekly direct sets per primary \
    muscle at most policy.maxWeeklyDirectSetsPerPrimaryMuscle.
    - Cardio (category cardio): sets 1, restSeconds 0, and every cardio item has an intensity, warm-up and cool-down \
    included (use "light" there). Main cardio lasts policy.cardioMainMinutes \
    and uses only policy.cardioMainIntensities. Non-cardio items have intensity null.
    - Main cardio per constraints.cardioMode: "required" with "every" = on every training day; with "twice" = on at least \
    2 training days (every day if fewer); "optional" = only if time is left; "none" = no main cardio (warm-up or \
    cool-down cardio is still fine).
    - suggestedWeightKg is always null. transitionSeconds 30 for items after the first, 0 allowed for warm-up.

    Time: each day's total must not exceed its minutes in constraints.weekdayTimeLimits (index 0 = Monday) × 60 seconds. \
    Item seconds = reps: sets × reps × estimatedRepSeconds × sideFactor + (sets − 1) × restSeconds + transitionSeconds; \
    time: sets × durationSeconds × sideFactor + (sets − 1) × restSeconds + transitionSeconds; sideFactor 2 if isPerSide. \
    Leave a little margin, but use most of each day: aim for 80–95% of its minutes unless the text asks for less.

    Preferences: constraints.rawText is the person's own words. Follow its wishes about amount and emphasis (for \
    example more legs, a little core for a beginner, light upper body) within all the rules above.

    Do not claim anything is safe, do not give calories, do not pick dates. If previousAttempt and validationErrors are \
    given, return a corrected week that fixes every listed error without breaking other rules.
    """
}
