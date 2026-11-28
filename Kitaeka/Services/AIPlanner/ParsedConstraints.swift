import Foundation

/// The planner's reading of the month's free text (SPEC §8.4). Nothing here is used until the user confirms it.
struct ParsedConstraints: Codable, Hashable, Sendable {
    static let supportedSchemaVersion = 1

    /// Something the text leaves open; the user answers and the text is parsed again (SPEC §3 解析確認).
    struct Ambiguity: Codable, Hashable, Sendable {
        var question: String
        /// Suggested answers; the user may also write their own.
        var options: [String]
    }

    var schemaVersion: Int
    /// Keys "1"…"7", ISO weekday (1 = Monday); 0 means no training that day.
    var weekdayTimeLimitMinutes: [String: Int]
    var requiredRestDays: [ISOWeekday]
    /// nil when the text does not say; asked on the confirm screen (SPEC §7.2).
    var cardioMode: CardioMode?
    var cardioFrequency: CardioFrequency?
    var excludedExerciseIDs: [String]
    var excludedEquipmentIDs: [String]
    var excludedTags: [RestrictionTag]
    var goals: [Goal]
    var ambiguities: [Ambiguity]
    /// Any mention of pain, injury, illness or medical advice. Never turned into guessed limits (SPEC §3).
    var healthConcernDetected: Bool
    var unsupportedRequests: [String]

    /// Minutes for each ISO weekday, Monday first; missing days count as 0.
    var weekdayMinutes: [Int] {
        (1...7).map { max(weekdayTimeLimitMinutes[String($0)] ?? 0, 0) }
    }

    /// Blocks generation until resolved (SPEC §8.4).
    var needsAnswers: Bool {
        !ambiguities.isEmpty
    }
}

/// Builders for strict Structured Outputs schemas (SPEC §8.2): every property required, no extra properties,
/// optional values as a type union with null.
enum StrictSchema {
    static func object(_ properties: [(String, [String: Any])]) -> [String: Any] {
        [
            "type": "object",
            "additionalProperties": false,
            "required": properties.map(\.0),
            "properties": Dictionary(uniqueKeysWithValues: properties),
        ]
    }

    static func array(_ items: [String: Any]) -> [String: Any] {
        ["type": "array", "items": items]
    }

    static var string: [String: Any] { ["type": "string"] }
    static var integer: [String: Any] { ["type": "integer"] }
    static var boolean: [String: Any] { ["type": "boolean"] }
    static var nullableInteger: [String: Any] { ["type": ["integer", "null"]] }
    static var nullableNumber: [String: Any] { ["type": ["number", "null"]] }

    static func enumeration(_ values: [String]) -> [String: Any] {
        ["type": "string", "enum": values]
    }

    static func nullableEnumeration(_ values: [String]) -> [String: Any] {
        ["type": ["string", "null"], "enum": values.map { $0 as Any } + [NSNull()]]
    }

    static func integers(_ values: [Int]) -> [String: Any] {
        ["type": "integer", "enum": values]
    }

    static func data(_ schema: [String: Any]) -> Data {
        // Built from literals only, so serialisation cannot fail.
        (try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys])) ?? Data()
    }
}

extension ParsedConstraints {
    /// `knownExerciseIDs` and `equipmentIDs` limit exclusions to things that exist.
    static func schema(knownExerciseIDs: [String], equipmentIDs: [String]) -> [String: Any] {
        StrictSchema.object([
            ("schemaVersion", StrictSchema.integers([supportedSchemaVersion])),
            ("weekdayTimeLimitMinutes", StrictSchema.object((1...7).map { (String($0), StrictSchema.integer) })),
            ("requiredRestDays", StrictSchema.array(StrictSchema.integers(Array(1...7)))),
            ("cardioMode", StrictSchema.nullableEnumeration(CardioMode.allCases.map(\.rawValue))),
            ("cardioFrequency", StrictSchema.nullableEnumeration(CardioFrequency.allCases.map(\.rawValue))),
            ("excludedExerciseIDs", StrictSchema.array(StrictSchema.enumeration(knownExerciseIDs))),
            ("excludedEquipmentIDs", StrictSchema.array(StrictSchema.enumeration(equipmentIDs))),
            ("excludedTags", StrictSchema.array(StrictSchema.enumeration(RestrictionTag.allCases.map(\.rawValue)))),
            ("goals", StrictSchema.array(StrictSchema.enumeration(Goal.allCases.map(\.rawValue)))),
            ("ambiguities", StrictSchema.array(StrictSchema.object([
                ("question", StrictSchema.string),
                ("options", StrictSchema.array(StrictSchema.string)),
            ]))),
            ("healthConcernDetected", StrictSchema.boolean),
            ("unsupportedRequests", StrictSchema.array(StrictSchema.string)),
        ])
    }
}

extension WeeklyTemplate {
    /// `exerciseIDs` is the allowlist, so the model cannot name anything else (SPEC §8.3 step 2).
    static func schema(exerciseIDs: [String]) -> [String: Any] {
        let item = StrictSchema.object([
            ("exerciseID", StrictSchema.enumeration(exerciseIDs)),
            ("role", StrictSchema.enumeration(ExerciseRole.allCases.map(\.rawValue))),
            ("trackingMode", StrictSchema.enumeration(TrackingMode.allCases.map(\.rawValue))),
            ("sets", StrictSchema.integer),
            ("reps", StrictSchema.nullableInteger),
            ("durationSeconds", StrictSchema.nullableInteger),
            ("restSeconds", StrictSchema.integer),
            ("estimatedRepSeconds", StrictSchema.nullableInteger),
            ("suggestedWeightKg", StrictSchema.nullableNumber),
            ("intensity", StrictSchema.nullableEnumeration(Intensity.allCases.map(\.rawValue))),
            ("transitionSeconds", StrictSchema.integer),
        ])
        return StrictSchema.object([
            ("schemaVersion", StrictSchema.integers([supportedSchemaVersion])),
            ("summary", StrictSchema.string),
            ("days", StrictSchema.array(StrictSchema.object([
                ("weekday", StrictSchema.integers(Array(1...7))),
                ("dayType", StrictSchema.enumeration(DayType.allCases.map(\.rawValue))),
                ("title", StrictSchema.string),
                ("items", StrictSchema.array(item)),
            ]))),
        ])
    }
}
