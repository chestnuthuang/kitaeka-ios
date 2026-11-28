import Foundation
import SwiftData

/// What a session item was when trained, so history survives later edits or deletions (SPEC §6).
/// A swapped item records both the planned and the performed exercise.
struct SessionItemSnapshot: Codable, Hashable, Identifiable, Sendable {
    var plannedItemID: UUID
    var plannedExerciseID: String
    var performedExerciseID: String
    var nameZh: String
    var nameEn: String
    var role: ExerciseRole
    var trackingMode: TrackingMode
    var sets: Int
    var reps: Int?
    var durationSeconds: Int?
    var restSeconds: Int
    var estimatedRepSeconds: Int?
    /// Optional so snapshots saved before it existed still decode.
    var transitionSeconds: Int?
    var intensity: Intensity?
    /// MET used for this item's calorie share; nil means the session cannot be estimated.
    var metValue: Double?
    var skipped: Bool
    /// Taken out when today was shortened (SPEC §8.8); unlike skipped it is no longer part of today's target.
    /// Optional so snapshots saved before it existed still decode.
    var removed: Bool?

    var id: UUID { plannedItemID }
    var isRemoved: Bool { removed ?? false }
    var isSwapped: Bool { plannedExerciseID != performedExerciseID }
}

/// A running countdown, persisted as an end time or the seconds left while paused so it survives the app being
/// suspended or relaunched (SPEC §5.2).
struct TimerState: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case rest, exercise
    }

    var kind: Kind
    var plannedItemID: UUID
    var setIndex: Int
    var targetEndAt: Date?
    var pausedRemainingSeconds: Int?
}

@Model
final class WorkoutSession {
    @Attribute(.unique) var id: UUID
    var workoutDayID: UUID?
    /// Local "YYYY-MM-DD" of the start; a session past midnight belongs to its start date.
    var localDate: String
    var planVersion: Int
    var startedAt: Date
    var endedAt: Date?
    var status: SessionStatus
    /// nil for a one-off location that is not in the list (SPEC §8.10).
    var gymID: UUID?
    var gymNameSnapshot: String
    /// The location's equipment when trained, or the one-off location's; checked for missing equipment.
    var equipmentIDsSnapshot: [String] = []
    var activeSeconds: Int
    var elapsedSeconds: Int
    var estimatedKcal: Double?
    var weightKgSnapshot: Double?
    var feedback: Feedback?
    /// JSON of `[SessionItemSnapshot]`; see `StoredJSON`.
    var itemsSnapshotData = Data()
    /// JSON of `TimerState`; see `StoredJSON`.
    var timerStateData: Data?
    /// When the current stretch of training began; a partial session continued later the same day adds only
    /// its new stretch to `elapsedSeconds`. nil once ended.
    var segmentStartedAt: Date?

    init(
        id: UUID = UUID(),
        workoutDayID: UUID?,
        localDate: String,
        planVersion: Int,
        startedAt: Date,
        status: SessionStatus = .inProgress,
        gymID: UUID?,
        gymNameSnapshot: String,
        equipmentIDs: [String],
        weightKgSnapshot: Double?,
        itemsSnapshot: [SessionItemSnapshot]
    ) {
        self.id = id
        self.workoutDayID = workoutDayID
        self.localDate = localDate
        self.planVersion = planVersion
        self.startedAt = startedAt
        self.status = status
        self.gymID = gymID
        self.gymNameSnapshot = gymNameSnapshot
        equipmentIDsSnapshot = equipmentIDs
        activeSeconds = 0
        elapsedSeconds = 0
        self.weightKgSnapshot = weightKgSnapshot
        itemsSnapshotData = StoredJSON.encode(itemsSnapshot)
    }

    var itemsSnapshot: [SessionItemSnapshot] {
        get { StoredJSON.decode([SessionItemSnapshot].self, from: itemsSnapshotData) ?? [] }
        set { itemsSnapshotData = StoredJSON.encode(newValue) }
    }

    var timerState: TimerState? {
        get { timerStateData.flatMap { StoredJSON.decode(TimerState.self, from: $0) } }
        set { timerStateData = newValue.map(StoredJSON.encode) }
    }

    var location: TrainingLocation {
        TrainingLocation(gymID: gymID, name: gymNameSnapshot, equipmentIDs: equipmentIDsSnapshot)
    }
}

/// One set. `(sessionID, plannedItemID, index)` is unique: saving the same set again updates it instead of
/// adding a second row, so a double tap cannot create duplicates (SPEC §6).
@Model
final class SetLog {
    #Unique<SetLog>([\.sessionID, \.plannedItemID, \.index])

    var id: UUID
    var sessionID: UUID
    var plannedItemID: UUID
    var index: Int
    var actualReps: Int?
    var actualWeightKg: Double?
    var actualDurationSeconds: Int?
    var status: SetStatus
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        sessionID: UUID,
        plannedItemID: UUID,
        index: Int,
        actualReps: Int? = nil,
        actualWeightKg: Double? = nil,
        actualDurationSeconds: Int? = nil,
        status: SetStatus,
        completedAt: Date?
    ) {
        self.id = id
        self.sessionID = sessionID
        self.plannedItemID = plannedItemID
        self.index = index
        self.actualReps = actualReps
        self.actualWeightKg = actualWeightKg
        self.actualDurationSeconds = actualDurationSeconds
        self.status = status
        self.completedAt = completedAt
    }
}
