import Foundation

/// Which planned day counts for each date: the day trained if any, otherwise the newest plan version's
/// (SPEC §10: history follows the version in effect that day).
enum PlanCalendar {
    @MainActor
    static func effectiveDays(_ days: [WorkoutDay], plans: [WorkoutPlan], trainedDayIDs: Set<UUID>) -> [String: WorkoutDay] {
        let versions = Dictionary(plans.map { ($0.id, $0.version) }, uniquingKeysWith: max)
        var result: [String: WorkoutDay] = [:]
        for day in days {
            guard let current = result[day.localDate] else {
                result[day.localDate] = day
                continue
            }
            if trainedDayIDs.contains(current.id) { continue }
            if trainedDayIDs.contains(day.id) || (versions[day.planID] ?? 0) > (versions[current.planID] ?? 0) {
                result[day.localDate] = day
            }
        }
        return result
    }

    /// The day's status from its session's snapshot and logs, or from the plan when not started.
    @MainActor
    static func status(of day: WorkoutDay, session: WorkoutSession?, logs: [SetLog], today: LocalDate) -> DayStatus {
        let date = LocalDate(day.localDate) ?? today
        let planned = session?.itemsSnapshot ?? day.items.map { WorkoutSessionService.snapshot($0, exercise: nil) }
        let totals = SessionProgress.totals(planned, logs: logs)
        let input = DayStatus.Input(
            date: date, dayType: day.dayType, sessionStatus: session?.status,
            completeSets: totals.complete, loggedSets: totals.logged, plannedSets: totals.planned
        )
        return DayStatus.resolve(input, today: today)
    }
}

/// One month of the Progress tab (SPEC §5.5). Only real records; no placeholder numbers.
struct MonthSummary: Equatable, Sendable {
    struct Day: Sendable {
        var date: LocalDate
        var status: DayStatus
    }

    struct Session: Sendable {
        var date: LocalDate
        var status: SessionStatus
        var activeSeconds: Int
        var estimatedKcal: Double?
    }

    struct Week: Equatable, Sendable {
        /// First date of the week inside the month.
        var start: LocalDate
        var minutes: Int
    }

    var completedDays: Int
    var partialDays: Int
    var minutes: Int
    var kcal: CalorieEstimator.MonthTotal
    var completion: CompletionRate
    var weeks: [Week]

    /// `month` is any date in the month. Sessions still running are left out; abandoned ones did no training.
    static func make(month: LocalDate, today: LocalDate, days: [Day], sessions: [Session]) -> MonthSummary {
        let first = month.firstOfMonth
        let last = month.lastOfMonth
        let monthDays = days.filter { $0.date >= first && $0.date <= last }
        let trained = sessions.filter {
            $0.date >= first && $0.date <= last && ($0.status == .completed || $0.status == .partial)
        }

        var weeks: [Week] = []
        var start = first
        while start <= last {
            let end = min(start.adding(days: 7 - start.isoWeekday), last)
            let seconds = trained.filter { $0.date >= start && $0.date <= end }.reduce(0) { $0 + $1.activeSeconds }
            weeks.append(Week(start: start, minutes: seconds / 60))
            start = end.adding(days: 1)
        }

        return MonthSummary(
            completedDays: monthDays.filter { $0.status == .completed }.count,
            partialDays: monthDays.filter { $0.status == .partial }.count,
            minutes: trained.reduce(0) { $0 + $1.activeSeconds } / 60,
            kcal: CalorieEstimator.month(trained.map(\.estimatedKcal)),
            completion: CompletionRate.compute(monthDays.map { ($0.date, $0.status) }, today: today),
            weeks: weeks
        )
    }
}
