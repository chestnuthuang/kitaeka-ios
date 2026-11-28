import Foundation

/// Hard limits every exercise must pass, whether planned or swapped in.
struct ExerciseFilter: Sendable {
    var constraints: ConstraintsSnapshot?
    /// Real mode: only reviewed exercises (SPEC §7 檢核門檻).
    var requireReviewed: Bool

    func allows(_ exercise: ExerciseRecord) -> Bool {
        if requireReviewed, !(exercise.reviewStatus == .reviewed && exercise.tagsReviewed) { return false }
        guard let constraints else { return true }
        if constraints.excludedExerciseIDs.contains(exercise.id) { return false }
        if !constraints.excludedEquipmentIDs.isEmpty, exercise.equipmentIDs.contains(where: constraints.excludedEquipmentIDs.contains) { return false }
        if !constraints.excludedTags.isEmpty {
            // Unreviewed tags are not assumed safe.
            if !exercise.tagsReviewed { return false }
            if exercise.restrictionTags.contains(where: constraints.excludedTags.contains) { return false }
        }
        return true
    }
}

/// Alternatives and swaps, computed locally from the exercise database; works offline, never calls the AI
/// (SPEC §8.9, §7.1). Limits are never relaxed to find something: no candidate means none.
enum AlternativeFinder {
    static let maxStoredAlternatives = 3

    /// Kinds of equipment the stored alternatives try to cover, in order.
    enum Kind: Int, Comparable, Sendable {
        case machine, portable, bodyweight

        /// A bench alone counts as bodyweight: it is furniture, not a machine.
        static func of(_ exercise: ExerciseRecord) -> Kind {
            if exercise.equipmentIDs.contains(where: { ["dumbbell", "resistance_band"].contains($0) }) { return .portable }
            if exercise.equipmentIDs.allSatisfy({ [Equipment.bodyweightID, "bench"].contains($0) }) { return .bodyweight }
            return .machine
        }

        static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    static func isAvailable(_ exercise: ExerciseRecord, equipment: Set<String>) -> Bool {
        exercise.equipmentIDs.allSatisfy { $0 == Equipment.bodyweightID || equipment.contains($0) }
    }

    static func missingEquipment(_ exercise: ExerciseRecord, equipment: Set<String>) -> [String] {
        exercise.equipmentIDs.filter { $0 != Equipment.bodyweightID && !equipment.contains($0) }
    }

    /// Everything that can stand in for `original` in `role`: closest difficulty first, then dumbbells before bands
    /// (closer to a machine's load), then by name.
    static func candidates(
        for original: ExerciseRecord,
        role: ExerciseRole,
        in exercises: [ExerciseRecord],
        filter: ExerciseFilter
    ) -> [ExerciseRecord] {
        exercises
            .filter { $0.id != original.id && $0.allowedRoles.contains(role) && filter.allows($0) && matches($0, original) }
            .sorted { lhs, rhs in
                let left = abs(difficultyRank(lhs) - difficultyRank(original))
                let right = abs(difficultyRank(rhs) - difficultyRank(original))
                if left != right { return left < right }
                let leftBand = lhs.equipmentIDs.contains("resistance_band")
                if leftBand != rhs.equipmentIDs.contains("resistance_band") { return !leftBand }
                return lhs.nameEn < rhs.nameEn
            }
    }

    private static func matches(_ candidate: ExerciseRecord, _ original: ExerciseRecord) -> Bool {
        if original.category == .cardio {
            // Cardio keeps its time and intensity, so any cardio passing the limits will do (SPEC §7.1).
            return candidate.category == .cardio
        }
        guard candidate.category == original.category, candidate.movementPattern == original.movementPattern else { return false }
        if [.isolation, .core].contains(original.movementPattern) {
            return Set(candidate.primaryMuscles) == Set(original.primaryMuscles)
        }
        return !Set(candidate.primaryMuscles).isDisjoint(with: original.primaryMuscles)
    }

    private static func difficultyRank(_ exercise: ExerciseRecord) -> Int {
        Difficulty.allCases.firstIndex(of: exercise.difficulty)!
    }

    /// Up to three alternatives stored with a main item, covering where possible another machine, then dumbbell
    /// or band, then bodyweight (SPEC §8.9 產生備用). Empty means「無備用」.
    static func planAlternatives(
        for original: ExerciseRecord,
        role: ExerciseRole,
        in exercises: [ExerciseRecord],
        filter: ExerciseFilter
    ) -> [String] {
        let all = candidates(for: original, role: role, in: exercises, filter: filter)
        var chosen: [ExerciseRecord] = []
        for kind in [Kind.machine, .portable, .bodyweight] {
            let pick = all.first { Kind.of($0) == kind && Set($0.equipmentIDs) != Set(original.equipmentIDs) && !chosen.contains($0) }
            if let pick { chosen.append(pick) }
        }
        for candidate in all where chosen.count < maxStoredAlternatives && !chosen.contains(candidate) {
            chosen.append(candidate)
        }
        return chosen.prefix(maxStoredAlternatives).map(\.id)
    }

    /// What can replace an item here: its stored alternatives that this location has, then anything else from the
    /// whole database that fits (SPEC §8.9 開始訓練時).
    static func suggestions(
        for original: ExerciseRecord,
        role: ExerciseRole,
        stored: [String],
        in exercises: [ExerciseRecord],
        filter: ExerciseFilter,
        equipment: Set<String>
    ) -> [ExerciseRecord] {
        let candidates = candidates(for: original, role: role, in: exercises, filter: filter)
            .filter { isAvailable($0, equipment: equipment) }
        let storedFirst = stored.compactMap { id in candidates.first { $0.id == id } }
        return storedFirst + candidates.filter { !stored.contains($0.id) }
    }
}

/// Changes to today's session items. They never touch the plan or the location's saved equipment.
enum SessionAdjustment {
    /// Swaps keep sets and rest; reps or seconds carry over when the tracking mode matches, otherwise the policy's
    /// defaults are used. Weight starts empty because different equipment does not convert (SPEC §8.9 替換後).
    static func swap(_ item: SessionItemSnapshot, to exercise: ExerciseRecord, defaults: TrainingPolicy.SwapDefaults) -> SessionItemSnapshot {
        var swapped = item
        swapped.performedExerciseID = exercise.id
        swapped.nameZh = exercise.nameZh
        swapped.nameEn = exercise.nameEn
        swapped.metValue = CalorieEstimator.met(for: exercise, intensity: item.intensity)
        swapped.skipped = false
        if exercise.trackingMode != item.trackingMode {
            swapped.trackingMode = exercise.trackingMode
            switch exercise.trackingMode {
            case .reps:
                swapped.reps = defaults.reps
                swapped.estimatedRepSeconds = defaults.estimatedRepSeconds
                swapped.durationSeconds = nil
            case .time:
                swapped.durationSeconds = defaults.durationSeconds
                swapped.reps = nil
                swapped.estimatedRepSeconds = nil
            }
        }
        return swapped
    }

    /// Items that need equipment this location lacks. Items already started or skipped are left alone.
    static func missing(
        _ items: [SessionItemSnapshot],
        exercises: [String: ExerciseRecord],
        equipment: Set<String>,
        loggedItemIDs: Set<UUID>
    ) -> [SessionItemSnapshot] {
        items.filter { item in
            guard !item.skipped, !loggedItemIDs.contains(item.plannedItemID), let exercise = exercises[item.performedExerciseID] else { return false }
            return !AlternativeFinder.isAvailable(exercise, equipment: equipment)
        }
    }

    /// Planned length of the session's items, to warn when swaps push the day over its time limit.
    static func estimatedSeconds(_ items: [SessionItemSnapshot], exercises: [String: ExerciseRecord]) -> Int {
        items.filter { !$0.skipped }.reduce(0) {
            $0 + (WorkoutTimeEstimator.seconds(for: $1.planned, isPerSide: exercises[$1.performedExerciseID]?.isPerSide ?? false) ?? 0)
        }
    }
}
