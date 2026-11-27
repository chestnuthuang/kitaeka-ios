import Foundation
import SwiftData

/// One version of a month's plan. A new version replaces only future days without a session; history keeps the
/// version it was trained under (SPEC §9).
@Model
final class WorkoutPlan {
    @Attribute(.unique) var id: UUID
    /// "YYYY-MM"
    var monthKey: String
    var version: Int
    /// JSON of `ConstraintsSnapshot`; see `StoredJSON`.
    var constraintsData = Data()
    var policyVersion: Int
    var createdAt: Date
    /// Local "YYYY-MM-DD".
    var effectiveFrom: String
    var status: PlanStatus
    /// Built from the bundled demo template, not from the user's constraints; shown as「示範資料」(SPEC §11).
    var isDemo: Bool = false

    init(
        id: UUID = UUID(),
        monthKey: String,
        version: Int,
        constraintsSnapshot: ConstraintsSnapshot?,
        policyVersion: Int,
        createdAt: Date,
        effectiveFrom: String,
        status: PlanStatus,
        isDemo: Bool = false
    ) {
        self.id = id
        self.monthKey = monthKey
        self.version = version
        constraintsData = constraintsSnapshot.map(StoredJSON.encode) ?? Data()
        self.policyVersion = policyVersion
        self.createdAt = createdAt
        self.effectiveFrom = effectiveFrom
        self.status = status
        self.isDemo = isDemo
    }

    var constraintsSnapshot: ConstraintsSnapshot? {
        StoredJSON.decode(ConstraintsSnapshot.self, from: constraintsData)
    }
}

/// One item of a day. Kept inside its day so order and alternatives travel with it.
struct PlannedExercise: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var exerciseID: String
    var order: Int
    var role: ExerciseRole
    var trackingMode: TrackingMode
    var sets: Int
    var reps: Int?
    var durationSeconds: Int?
    var restSeconds: Int
    var estimatedRepSeconds: Int?
    var suggestedWeightKg: Double?
    /// Cardio only.
    var intensity: Intensity?
    var transitionSeconds: Int
    /// Computed locally (SPEC §8.9), at most 3 for a main item.
    var alternativeExerciseIDs: [String]
}

@Model
final class WorkoutDay {
    @Attribute(.unique) var id: UUID
    var planID: UUID
    /// Local "YYYY-MM-DD"; never shifted when travelling across time zones.
    var localDate: String
    var timeZoneID: String
    var dayType: DayType
    var title: String
    var timeBudgetSeconds: Int
    /// JSON of `[PlannedExercise]`; see `StoredJSON`.
    var itemsData = Data()

    init(
        id: UUID = UUID(),
        planID: UUID,
        localDate: String,
        timeZoneID: String,
        dayType: DayType,
        title: String,
        timeBudgetSeconds: Int,
        items: [PlannedExercise]
    ) {
        self.id = id
        self.planID = planID
        self.localDate = localDate
        self.timeZoneID = timeZoneID
        self.dayType = dayType
        self.title = title
        self.timeBudgetSeconds = timeBudgetSeconds
        itemsData = StoredJSON.encode(items)
    }

    var items: [PlannedExercise] {
        get { StoredJSON.decode([PlannedExercise].self, from: itemsData) ?? [] }
        set { itemsData = StoredJSON.encode(newValue) }
    }

    var orderedItems: [PlannedExercise] {
        items.sorted { $0.order < $1.order }
    }
}
