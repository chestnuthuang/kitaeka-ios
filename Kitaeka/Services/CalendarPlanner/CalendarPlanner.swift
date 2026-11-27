import Foundation
import SwiftData

/// Turns a weekly template into dated days and activates plan versions (SPEC §8.3 steps 7–8, §9).
enum CalendarPlanner {
    /// Today if it has no session yet, otherwise tomorrow (SPEC §9).
    static func effectiveFrom(today: LocalDate, todayHasSession: Bool) -> LocalDate {
        todayHasSession ? today.adding(days: 1) : today
    }

    /// One day per date from `from` through the end of that month, repeating the template every week without
    /// progression. Past dates are never created.
    static func expand(
        _ template: WeeklyTemplate,
        planID: UUID,
        from: LocalDate,
        timeZoneID: String,
        constraints: ConstraintsSnapshot,
        alternatives: [String: [String]] = [:]
    ) -> [WorkoutDay] {
        let byWeekday = Dictionary(template.days.map { ($0.weekday, $0) }, uniquingKeysWith: { first, _ in first })
        return from.through(from.lastOfMonth).compactMap { date in
            guard let day = byWeekday[date.isoWeekday] else { return nil }
            return WorkoutDay(
                planID: planID,
                localDate: date.string,
                timeZoneID: timeZoneID,
                dayType: day.dayType,
                title: day.title,
                timeBudgetSeconds: constraints.timeLimitMinutes(for: date.isoWeekday) * 60,
                items: day.items.enumerated().map { order, item in
                    var planned = item.planned(order: order)
                    if item.role == .main { planned.alternativeExerciseIDs = alternatives[item.exerciseID] ?? [] }
                    return planned
                }
            )
        }
    }

    /// Activates a new version in one save: older versions of the month are archived, and their days from
    /// `effectiveFrom` on that have no session are replaced. History is never rewritten.
    @MainActor
    @discardableResult
    static func activate(
        _ template: WeeklyTemplate,
        constraints: ConstraintsSnapshot,
        effectiveFrom: LocalDate,
        timeZoneID: String,
        policyVersion: Int,
        isDemo: Bool,
        alternatives: [String: [String]],
        in context: ModelContext,
        now: Date
    ) throws -> WorkoutPlan {
        let monthKey = effectiveFrom.monthKey
        let existing = try context.fetch(FetchDescriptor<WorkoutPlan>(predicate: #Predicate { $0.monthKey == monthKey }))
        let sessionDayIDs = Set(try context.fetch(FetchDescriptor<WorkoutSession>()).compactMap(\.workoutDayID))

        for plan in existing where plan.status != .archived {
            plan.status = .archived
            let planID = plan.id
            let days = try context.fetch(FetchDescriptor<WorkoutDay>(predicate: #Predicate { $0.planID == planID }))
            for day in days where !sessionDayIDs.contains(day.id) {
                if let date = LocalDate(day.localDate), date >= effectiveFrom {
                    context.delete(day)
                }
            }
        }

        let plan = WorkoutPlan(
            monthKey: monthKey,
            version: (existing.map(\.version).max() ?? 0) + 1,
            constraintsSnapshot: constraints,
            policyVersion: policyVersion,
            createdAt: now,
            effectiveFrom: effectiveFrom.string,
            status: .active,
            isDemo: isDemo
        )
        context.insert(plan)

        // A date that already has a trained day keeps it; the new version starts on the other dates.
        let keptDates = Set(try context.fetch(FetchDescriptor<WorkoutDay>()).filter { sessionDayIDs.contains($0.id) }.map(\.localDate))
        for day in expand(template, planID: plan.id, from: effectiveFrom, timeZoneID: timeZoneID, constraints: constraints, alternatives: alternatives)
        where !keptDates.contains(day.localDate) {
            context.insert(day)
        }
        try context.save()
        return plan
    }
}
