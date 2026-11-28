import Foundation
import SwiftData

/// Starts, records and ends sessions. Every set is saved the moment it changes (SPEC §6).
@MainActor
struct WorkoutSessionService {
    /// A session left without a tap for this long asks how long it really was before ending (SPEC §10).
    static let idleConfirmationSeconds: TimeInterval = 15 * 60

    let context: ModelContext

    func session(forDay dayID: UUID) throws -> WorkoutSession? {
        try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.workoutDayID == dayID })).first
    }

    func logs(_ session: WorkoutSession) throws -> [SetLog] {
        let sessionID = session.id
        return try context.fetch(FetchDescriptor<SetLog>(
            predicate: #Predicate { $0.sessionID == sessionID },
            sortBy: [SortDescriptor(\.index)]
        ))
    }

    /// One session per training day. A partial session from today is continued instead of starting another.
    /// `swaps` and `skips` are the choices from the missing-equipment check; they change only this session.
    func start(
        day: WorkoutDay,
        planVersion: Int,
        location: TrainingLocation,
        weightKg: Double?,
        exercises: [String: Exercise],
        today: LocalDate,
        now: Date,
        swaps: [UUID: ExerciseRecord] = [:],
        skips: Set<UUID> = [],
        swapDefaults: TrainingPolicy.SwapDefaults? = nil
    ) throws -> WorkoutSession {
        if let existing = try session(forDay: day.id) {
            if existing.status != .inProgress, existing.status != .completed, existing.localDate == today.string {
                existing.status = .inProgress
                existing.endedAt = nil
                existing.segmentStartedAt = now
                try context.save()
            }
            return existing
        }
        let session = WorkoutSession(
            workoutDayID: day.id,
            localDate: day.localDate,
            planVersion: planVersion,
            startedAt: now,
            gymID: location.gymID,
            gymNameSnapshot: location.name,
            equipmentIDs: location.equipmentIDs,
            weightKgSnapshot: weightKg,
            itemsSnapshot: day.orderedItems.map { Self.snapshot($0, exercise: exercises[$0.exerciseID]) }
        )
        session.segmentStartedAt = now
        context.insert(session)
        if let swapDefaults {
            adjust(session, swaps: swaps, skips: skips, defaults: swapDefaults)
        }
        try context.save()
        return session
    }

    /// Replaces or skips items for this session only; the plan stays as it was.
    func apply(_ session: WorkoutSession, swaps: [UUID: ExerciseRecord], skips: Set<UUID>, defaults: TrainingPolicy.SwapDefaults) throws {
        adjust(session, swaps: swaps, skips: skips, defaults: defaults)
        try context.save()
    }

    private func adjust(_ session: WorkoutSession, swaps: [UUID: ExerciseRecord], skips: Set<UUID>, defaults: TrainingPolicy.SwapDefaults) {
        session.itemsSnapshot = session.itemsSnapshot.map { item in
            if let exercise = swaps[item.plannedItemID] {
                return SessionAdjustment.swap(item, to: exercise, defaults: defaults)
            }
            var item = item
            if skips.contains(item.plannedItemID) { item.skipped = true }
            return item
        }
    }

    /// Moving mid-session; only items not yet started are checked again (SPEC §8.10).
    func switchLocation(_ session: WorkoutSession, to location: TrainingLocation) throws {
        session.gymID = location.gymID
        session.gymNameSnapshot = location.name
        session.equipmentIDsSnapshot = location.equipmentIDs
        try context.save()
    }

    /// The item as it will be trained, with names and MET copied in.
    static func snapshot(_ item: PlannedExercise, exercise: Exercise?) -> SessionItemSnapshot {
        SessionItemSnapshot(
            plannedItemID: item.id,
            plannedExerciseID: item.exerciseID,
            performedExerciseID: item.exerciseID,
            nameZh: exercise?.nameZh ?? item.exerciseID,
            nameEn: exercise?.nameEn ?? "",
            role: item.role,
            trackingMode: item.trackingMode,
            sets: item.sets,
            reps: item.reps,
            durationSeconds: item.durationSeconds,
            restSeconds: item.restSeconds,
            estimatedRepSeconds: item.estimatedRepSeconds,
            transitionSeconds: item.transitionSeconds,
            intensity: item.intensity,
            metValue: exercise.flatMap { CalorieEstimator.met(for: $0.record, intensity: item.intensity) },
            skipped: false
        )
    }

    /// Saving the same set again updates it; `(session, item, index)` is unique, so a double tap never adds a row.
    func logSet(
        _ session: WorkoutSession,
        item: UUID,
        index: Int,
        reps: Int? = nil,
        weightKg: Double? = nil,
        durationSeconds: Int? = nil,
        now: Date
    ) throws {
        let sessionID = session.id
        let existing = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionID == sessionID && $0.plannedItemID == item && $0.index == index
        })).first
        let log = existing ?? SetLog(sessionID: sessionID, plannedItemID: item, index: index, status: .done, completedAt: now)
        log.actualReps = reps
        log.actualWeightKg = weightKg
        log.actualDurationSeconds = durationSeconds
        log.status = .done
        log.completedAt = now
        if existing == nil { context.insert(log) }
        try context.save()
    }

    func undoSet(_ session: WorkoutSession, item: UUID, index: Int) throws {
        let sessionID = session.id
        let logs = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionID == sessionID && $0.plannedItemID == item && $0.index == index
        }))
        logs.forEach(context.delete)
        try context.save()
    }

    /// Today's shortened items for a session already started (SPEC §8.8 step 6).
    func applyShortened(_ session: WorkoutSession, items: [SessionItemSnapshot]) throws {
        session.itemsSnapshot = items
        try context.save()
    }

    /// Today's shortened items before starting: only today's day changes; the rest of the plan does not.
    func applyShortened(_ day: WorkoutDay, items: [SessionItemSnapshot]) throws {
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.plannedItemID, $0) })
        day.items = day.items.compactMap { planned in
            guard let item = byID[planned.id] else { return planned }
            if item.isRemoved { return nil }
            var planned = planned
            planned.sets = item.sets
            planned.durationSeconds = item.durationSeconds
            return planned
        }
        try context.save()
    }

    /// 太輕鬆／剛剛好／太吃力, used as input next time a plan is made (SPEC §8.11).
    func setFeedback(_ session: WorkoutSession, _ feedback: Feedback?) throws {
        session.feedback = feedback
        try context.save()
    }

    func setTimer(_ session: WorkoutSession, _ timer: TimerState?) throws {
        session.timerState = timer
        try context.save()
    }

    /// The last time the user did something in this session.
    func lastActivity(_ session: WorkoutSession) throws -> Date {
        let lastSet = try logs(session).compactMap(\.completedAt).max()
        return [lastSet, session.segmentStartedAt, session.startedAt].compactMap { $0 }.max()!
    }

    /// Ends the session as completed, partial or abandoned depending on what was logged, and estimates calories.
    func finish(_ session: WorkoutSession, endedAt: Date, isPerSide: (String) -> Bool) throws {
        let logs = try logs(session)
        let totals = SessionProgress.totals(session.itemsSnapshot, logs: logs)
        session.status = totals.planned > 0 && totals.complete >= totals.planned ? .completed
            : totals.logged > 0 ? .partial : .abandoned

        let segmentStart = session.segmentStartedAt ?? session.startedAt
        session.elapsedSeconds += max(Int(endedAt.timeIntervalSince(segmentStart)), 0)
        // No whole-workout pause yet, so active time equals elapsed time.
        session.activeSeconds = session.elapsedSeconds
        session.endedAt = endedAt
        session.segmentStartedAt = nil
        session.timerState = nil

        let items = session.itemsSnapshot.filter { !$0.skipped }.map { item in
            CalorieEstimator.Item(
                met: item.metValue,
                plannedSeconds: WorkoutTimeEstimator.seconds(for: item.planned, isPerSide: isPerSide(item.performedExerciseID)) ?? 0,
                completedFraction: SessionProgress.progress(of: item, logs: logs).fraction
            )
        }
        session.estimatedKcal = CalorieEstimator.session(weightKg: session.weightKgSnapshot, activeSeconds: session.activeSeconds, items: items)
        try context.save()
    }

    /// Sessions still open from an earlier day end as partial or abandoned at their last activity (SPEC §6).
    func closeStaleSessions(today: LocalDate, isPerSide: (String) -> Bool) throws {
        let todayString = today.string
        // Predicates on Codable enums are unreliable in SwiftData, so status is filtered here.
        let earlier = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.localDate < todayString }))
        for session in earlier where session.status == .inProgress {
            try finish(session, endedAt: lastActivity(session), isPerSide: isPerSide)
        }
    }
}

extension SessionItemSnapshot {
    /// As a plan item, for time estimates.
    var planned: PlannedExercise {
        PlannedExercise(
            id: plannedItemID, exerciseID: performedExerciseID, order: 0, role: role, trackingMode: trackingMode,
            sets: sets, reps: reps, durationSeconds: durationSeconds, restSeconds: restSeconds,
            estimatedRepSeconds: estimatedRepSeconds, suggestedWeightKg: nil,
            intensity: intensity, transitionSeconds: transitionSeconds ?? 0, alternativeExerciseIDs: []
        )
    }
}
