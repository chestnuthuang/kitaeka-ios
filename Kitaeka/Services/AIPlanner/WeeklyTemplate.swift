import Foundation

/// The seven-day template the planner returns (SPEC §8.5). The LLM never picks dates, claims safety or gives kcal;
/// everything here is checked by `PlanValidator` before use.
struct WeeklyTemplate: Codable, Hashable, Sendable {
    static let supportedSchemaVersion = 1

    struct Item: Codable, Hashable, Sendable {
        var exerciseID: String
        var role: ExerciseRole
        var trackingMode: TrackingMode
        var sets: Int
        var reps: Int?
        var durationSeconds: Int?
        var restSeconds: Int
        var estimatedRepSeconds: Int?
        var suggestedWeightKg: Double?
        var intensity: Intensity?
        var transitionSeconds: Int
    }

    struct Day: Codable, Hashable, Sendable {
        var weekday: ISOWeekday
        var dayType: DayType
        var title: String
        var items: [Item]
    }

    var schemaVersion: Int
    var summary: String
    var days: [Day]
}

extension WeeklyTemplate.Item {
    /// As a plan item, for time estimates. Alternatives are filled in later.
    func planned(order: Int, id: UUID = UUID()) -> PlannedExercise {
        PlannedExercise(
            id: id, exerciseID: exerciseID, order: order, role: role, trackingMode: trackingMode, sets: sets,
            reps: reps, durationSeconds: durationSeconds, restSeconds: restSeconds,
            estimatedRepSeconds: estimatedRepSeconds, suggestedWeightKg: suggestedWeightKg, intensity: intensity,
            transitionSeconds: transitionSeconds, alternativeExerciseIDs: []
        )
    }
}
