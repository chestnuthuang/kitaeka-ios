import Foundation

/// Fits the rest of today into the minutes left, locally and without the AI (SPEC §8.8, §7.1, §7.2). Done sets are
/// kept; only today changes once the user confirms the preview.
enum PlanShortener {
    struct Context {
        var minutesLeft: Int
        var cardioMode: CardioMode
        var level: TrainingPolicy.Level
        var minCooldownMinutes: Int
        /// Required cardio may be dropped only when the user says so (SPEC §7.2).
        var allowDroppingRequiredCardio: Bool
        var isPerSide: (String) -> Bool
        var isCardio: (String) -> Bool
    }

    enum Change: Equatable, Sendable {
        case removed(name: String)
        case fewerSets(name: String, from: Int, to: Int)
        case shorter(name: String, fromSeconds: Int, toSeconds: Int)
    }

    enum Outcome: Equatable, Sendable {
        /// Already fits; nothing to change.
        case fits
        case shortened(items: [SessionItemSnapshot], changes: [Change], seconds: Int)
        /// Even a warm-up, one main item and the cool-down do not fit: rest today (step 5).
        case suggestRest(neededSeconds: Int)
    }

    /// Seconds still to do for an item, given how many sets are complete.
    static func remainingSeconds(_ item: SessionItemSnapshot, completeSets: Int, isPerSide: Bool) -> Int {
        guard !item.skipped, !item.isRemoved else { return 0 }
        let left = item.sets - completeSets
        guard left > 0 else { return 0 }
        var planned = item.planned
        planned.sets = left
        if completeSets > 0 { planned.transitionSeconds = 0 }
        return WorkoutTimeEstimator.seconds(for: planned, isPerSide: isPerSide) ?? 0
    }

    static func shorten(_ items: [SessionItemSnapshot], completeSets: [UUID: Int], context: Context) -> Outcome {
        let budget = context.minutesLeft * 60
        var items = items
        var changes: [Change] = []
        func done(_ item: SessionItemSnapshot) -> Int { completeSets[item.plannedItemID] ?? 0 }
        func total() -> Int {
            items.reduce(0) { $0 + remainingSeconds($1, completeSets: done($1), isPerSide: context.isPerSide($1.performedExerciseID)) }
        }
        func active(_ index: Int) -> Bool { !items[index].skipped && !items[index].isRemoved }
        func isMainCardio(_ index: Int) -> Bool { items[index].role == .main && context.isCardio(items[index].performedExerciseID) }
        func untouched(_ index: Int) -> Bool { done(items[index]) == 0 }
        func remove(_ index: Int) {
            items[index].removed = true
            changes.append(.removed(name: items[index].nameZh))
        }

        guard total() > budget else { return .fits }

        // 1. Optional cardio goes first (SPEC §7.2).
        if context.cardioMode == .optional {
            for index in items.indices.reversed() where total() > budget && active(index) && isMainCardio(index) && untouched(index) {
                remove(index)
            }
        }

        // 2. The cool-down may shrink to the policy minimum, timed items only.
        let cooldown = items.indices.filter { active($0) && items[$0].role == .cooldown && items[$0].trackingMode == .time && untouched($0) }
        let cooldownSeconds = cooldown.reduce(0) { $0 + items[$1].sets * (items[$1].durationSeconds ?? 0) * (context.isPerSide(items[$1].performedExerciseID) ? 2 : 1) }
        let minimum = context.minCooldownMinutes * 60
        if total() > budget, cooldownSeconds > minimum {
            let ratio = Double(minimum) / Double(cooldownSeconds)
            for index in cooldown {
                let from = items[index].durationSeconds ?? 0
                let to = max(Int((Double(from) * ratio).rounded(.up)), 15)
                if to < from {
                    items[index].durationSeconds = to
                    changes.append(.shorter(name: items[index].nameZh, fromSeconds: from, toSeconds: to))
                }
            }
        }

        // 3. Main cardio shortens to the policy minimum before anything is removed (SPEC §7.1).
        let cardioMinimum = context.level.cardioMainMinutes.min * 60
        for index in items.indices.reversed() where total() > budget && active(index) && isMainCardio(index) && untouched(index) {
            let from = items[index].durationSeconds ?? 0
            if from > cardioMinimum {
                items[index].durationSeconds = cardioMinimum
                changes.append(.shorter(name: items[index].nameZh, fromSeconds: from, toSeconds: cardioMinimum))
            }
        }

        // 4. Main strength items, last first, down to one set (or the sets already done).
        for index in items.indices.reversed() where total() > budget && active(index) && items[index].role == .main && !isMainCardio(index) {
            let from = items[index].sets
            let to = max(done(items[index]), 1)
            if to < from {
                items[index].sets = to
                changes.append(.fewerSets(name: items[index].nameZh, from: from, to: to))
            }
        }

        // 5. Remove main strength items, last first, keeping at least one main item. When the user lets required
        // cardio go, one strength item stays, since the cardio may be removed next.
        func mainCount() -> Int { items.indices.filter { active($0) && items[$0].role == .main }.count }
        func strengthCount() -> Int { items.indices.filter { active($0) && items[$0].role == .main && !isMainCardio($0) }.count }
        func mayRemoveStrength() -> Bool { context.allowDroppingRequiredCardio ? strengthCount() > 1 : mainCount() > 1 }
        for index in items.indices.reversed() where total() > budget && active(index) && items[index].role == .main && !isMainCardio(index) && untouched(index) && mayRemoveStrength() {
            remove(index)
        }

        // 6. Required cardio only with the user's say-so.
        if context.allowDroppingRequiredCardio {
            for index in items.indices.reversed() where total() > budget && active(index) && isMainCardio(index) && untouched(index) && mainCount() > 1 {
                remove(index)
            }
        }

        let seconds = total()
        if seconds > budget { return .suggestRest(neededSeconds: seconds) }
        // A removed item no longer lists the cuts made to it before.
        return .shortened(items: items, changes: merged(changes), seconds: seconds)
    }

    private static func merged(_ changes: [Change]) -> [Change] {
        var result: [Change] = []
        for change in changes {
            if case .removed(let name) = change {
                result.removeAll { existing in
                    switch existing {
                    case .fewerSets(let other, _, _), .shorter(let other, _, _): other == name
                    case .removed: false
                    }
                }
            }
            result.append(change)
        }
        return result
    }
}
