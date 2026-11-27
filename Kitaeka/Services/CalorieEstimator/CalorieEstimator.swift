import Foundation

/// Local calorie estimate (SPEC §10 熱量): `kcal = MET × 3.5 × weightKg / 200 × minutes`. Total expenditure
/// including resting, not a watch measurement. Anything missing gives "無法估算", never 0 or a guess.
enum CalorieEstimator {
    /// One item's share of a session.
    struct Item: Sendable {
        var met: Double?
        var plannedSeconds: Int
        /// 0…1, how much of the item was done. Items at 0 are left out.
        var completedFraction: Double
    }

    struct MonthTotal: Equatable, Sendable {
        var kcal: Double
        var estimatedSessions: Int
        /// Sessions that could not be estimated and are not in `kcal`.
        var excludedSessions: Int
    }

    static func kcal(met: Double, weightKg: Double, minutes: Double) -> Double {
        met * 3.5 * weightKg / 200 * minutes
    }

    /// MET for an exercise: per intensity for cardio, otherwise the whole-activity value.
    static func met(for exercise: ExerciseRecord, intensity: Intensity?) -> Double? {
        if exercise.category == .cardio {
            guard let intensity else { return nil }
            return exercise.metByIntensity?[intensity]?.value
        }
        return exercise.metValue
    }

    /// Splits `activeSeconds` across completed items by how much of each was done, then sums each item's kcal.
    /// nil when weight or time is missing or any completed item has no MET.
    static func session(weightKg: Double?, activeSeconds: Int, items: [Item]) -> Double? {
        guard let weightKg, weightKg > 0, activeSeconds > 0 else { return nil }
        let done = items.filter { $0.completedFraction > 0 && $0.plannedSeconds > 0 }
        guard !done.isEmpty else { return nil }
        let shares = done.map { Double($0.plannedSeconds) * min($0.completedFraction, 1) }
        let totalShare = shares.reduce(0, +)
        var total = 0.0
        for (item, share) in zip(done, shares) {
            guard let met = item.met else { return nil }
            let minutes = Double(activeSeconds) * share / totalShare / 60
            total += kcal(met: met, weightKg: weightKg, minutes: minutes)
        }
        return total
    }

    /// Only sessions with an estimate are added; the rest are counted so the UI can say how many are missing.
    static func month(_ sessions: [Double?]) -> MonthTotal {
        let estimated = sessions.compactMap { $0 }
        return MonthTotal(
            kcal: estimated.reduce(0, +),
            estimatedSessions: estimated.count,
            excludedSessions: sessions.count - estimated.count
        )
    }
}
