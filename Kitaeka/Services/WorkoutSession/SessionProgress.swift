import Foundation

/// How far each item of a session has got, from its set logs.
struct ItemProgress: Equatable, Sendable {
    /// Sets fully done.
    var complete: Int
    /// Sets logged as done, including a timed set ended early.
    var logged: Int
    var planned: Int

    var isComplete: Bool { planned > 0 && complete >= planned }

    /// Share of the item done, for splitting calorie time: sets for reps, seconds for timed items.
    var fraction: Double
}

enum SessionProgress {
    /// A timed set ended before its target counts as logged but not complete (SPEC §7.1).
    static func isComplete(_ log: SetLog, item: SessionItemSnapshot) -> Bool {
        guard log.status == .done else { return false }
        switch item.trackingMode {
        case .reps: return true
        case .time: return (log.actualDurationSeconds ?? 0) >= (item.durationSeconds ?? 0)
        }
    }

    static func progress(of item: SessionItemSnapshot, logs: [SetLog]) -> ItemProgress {
        let done = logs.filter { $0.plannedItemID == item.plannedItemID && $0.status == .done && $0.index < item.sets }
        let complete = done.filter { isComplete($0, item: item) }.count
        let fraction: Double
        switch item.trackingMode {
        case .reps:
            fraction = item.sets > 0 ? Double(complete) / Double(item.sets) : 0
        case .time:
            let target = item.sets * (item.durationSeconds ?? 0)
            let actual = done.reduce(0) { $0 + min($1.actualDurationSeconds ?? 0, item.durationSeconds ?? 0) }
            fraction = target > 0 ? Double(actual) / Double(target) : 0
        }
        return ItemProgress(complete: complete, logged: done.count, planned: item.sets, fraction: fraction)
    }

    /// Skipped items still count as planned, so a day with a skipped item is never completed (SPEC §6). Items
    /// removed by shortening today are no longer planned.
    static func totals(_ items: [SessionItemSnapshot], logs: [SetLog]) -> (complete: Int, logged: Int, planned: Int) {
        items.filter { !$0.isRemoved }.reduce(into: (0, 0, 0)) { total, item in
            let progress = progress(of: item, logs: logs)
            total.complete += progress.complete
            total.logged += progress.logged
            total.planned += progress.planned
        }
    }
}
