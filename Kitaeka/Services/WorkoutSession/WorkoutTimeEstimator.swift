import Foundation

/// Planned duration of items and days (SPEC §10 時間). Reps and seconds are per side; the last set has no rest.
enum WorkoutTimeEstimator {
    /// nil when the item lacks the numbers its tracking mode needs.
    static func seconds(for item: PlannedExercise, isPerSide: Bool) -> Int? {
        let sideFactor = isPerSide ? 2 : 1
        let work: Int
        switch item.trackingMode {
        case .reps:
            guard let reps = item.reps, let repSeconds = item.estimatedRepSeconds else { return nil }
            work = item.sets * reps * repSeconds * sideFactor
        case .time:
            guard let duration = item.durationSeconds else { return nil }
            work = item.sets * duration * sideFactor
        }
        return work + max(item.sets - 1, 0) * item.restSeconds + item.transitionSeconds
    }

    /// Sum of all items, including warm-up, cool-down and transitions. nil if any item cannot be estimated.
    static func seconds(for items: [PlannedExercise], isPerSide: (String) -> Bool) -> Int? {
        var total = 0
        for item in items {
            guard let seconds = seconds(for: item, isPerSide: isPerSide(item.exerciseID)) else { return nil }
            total += seconds
        }
        return total
    }
}
