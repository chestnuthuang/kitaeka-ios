import Foundation

/// A day's state, derived from its plan and session and never stored (SPEC §6 日狀態).
enum DayStatus: String, Sendable {
    case rest, scheduled, inProgress, completed, partial, missed

    struct Input: Sendable {
        var date: LocalDate
        var dayType: DayType
        var sessionStatus: SessionStatus?
        /// Sets fully done; a timed set ended early is logged but not complete (SPEC §7.1).
        var completeSets: Int
        /// Sets logged as done, complete or not.
        var loggedSets: Int
        /// Sets the plan asks for.
        var plannedSets: Int
    }

    static func resolve(_ input: Input, today: LocalDate) -> DayStatus {
        if input.dayType == .rest { return .rest }
        if input.sessionStatus == .inProgress { return .inProgress }
        if input.plannedSets > 0, input.completeSets >= input.plannedSets { return .completed }
        if input.loggedSets > 0 { return .partial }
        return input.date < today ? .missed : .scheduled
    }
}

/// Fully completed training days ÷ training days due (SPEC §10 完成率).
struct CompletionRate: Equatable, Sendable {
    var completed: Int
    var due: Int
    /// Shown separately; not counted as completed.
    var partial: Int

    /// nil shows as "—".
    var rate: Double? {
        due == 0 ? nil : Double(completed) / Double(due)
    }

    /// Days before today are due; today counts only once it is completed. Rest days never count.
    static func compute(_ days: [(date: LocalDate, status: DayStatus)], today: LocalDate) -> CompletionRate {
        var result = CompletionRate(completed: 0, due: 0, partial: 0)
        for day in days where day.status != .rest {
            let isDue = day.date < today || (day.date == today && day.status == .completed)
            guard isDue else { continue }
            result.due += 1
            switch day.status {
            case .completed: result.completed += 1
            case .partial: result.partial += 1
            default: break
            }
        }
        return result
    }
}
