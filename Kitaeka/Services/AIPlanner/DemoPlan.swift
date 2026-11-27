import Foundation
import SwiftData

/// The bundled demo week (`mock_plan.json`), used until the real planner is connected (SPEC §14 Phase 2).
/// Plans made from it are marked `isDemo` and shown as「示範資料」, never as a recommendation.
@MainActor
enum DemoPlan {
    enum LoadError: LocalizedError {
        case invalidTemplate([PlanValidationError])

        var errorDescription: String? {
            switch self {
            case .invalidTemplate(let errors): "示範課表未通過驗證：" + errors.map(\.message).joined(separator: "；")
            }
        }
    }

    /// The constraints the demo week was written for: weekdays 30 min, weekends 60, Wednesday off, cardio every
    /// training day.
    nonisolated static func constraints(monthKey: String) -> ConstraintsSnapshot {
        ConstraintsSnapshot(
            monthKey: monthKey,
            rawText: "示範資料：平日 30 分鐘，週末 60 分鐘，週三休息，每個訓練日都有有氧。",
            goals: [.habit],
            weekdayTimeLimits: [30, 30, 0, 30, 30, 60, 60],
            excludedExerciseIDs: [],
            excludedEquipmentIDs: [],
            excludedTags: [],
            requiredRestDays: [3],
            cardioMode: .required,
            cardioFrequency: .every,
            professionalRestrictions: ""
        )
    }

    nonisolated static func loadTemplate(from bundle: Bundle = .main) throws -> WeeklyTemplate {
        guard let url = bundle.url(forResource: "mock_plan", withExtension: "json") else { throw SeedError.missingFile("mock_plan.json") }
        return try JSONDecoder().decode(WeeklyTemplate.self, from: Data(contentsOf: url))
    }

    /// Validates the demo week against the seed and the default location, then activates it from today (or
    /// tomorrow if today already has a session) through the end of the month.
    @discardableResult
    static func activate(in context: ModelContext, now: Date, timeZone: TimeZone) throws -> WorkoutPlan {
        let gym = try GymStore.defaultGym(in: context, now: now)
        let today = LocalDate(now, in: timeZone)
        let constraints = constraints(monthKey: today.monthKey)
        let policy = try TrainingPolicy.loadBundled()
        let template = try loadTemplate()

        let exercises = try context.fetch(FetchDescriptor<Exercise>()).map(\.record)
        let validation = PlanValidationContext(
            exercises: Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) }),
            availableEquipmentIDs: Set(gym.availableEquipmentIDs),
            constraints: constraints,
            experience: .beginner,
            policy: policy,
            requireReviewed: false,
            hasWeightHistory: false
        )
        let errors = PlanValidator.validate(template, context: validation)
        guard errors.isEmpty else { throw LoadError.invalidTemplate(errors) }

        let todayString = today.string
        let todayHasSession = try context.fetchCount(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.localDate == todayString })) > 0
        return try CalendarPlanner.activate(
            template,
            constraints: constraints,
            effectiveFrom: CalendarPlanner.effectiveFrom(today: today, todayHasSession: todayHasSession),
            timeZoneID: timeZone.identifier,
            policyVersion: policy.policyVersion,
            isDemo: true,
            alternatives: alternatives(for: template, exercises: exercises, filter: ExerciseFilter(constraints: constraints, requireReviewed: false)),
            in: context,
            now: now
        )
    }

    /// Stored alternatives for every main exercise of the template (SPEC §8.3 step 6).
    nonisolated static func alternatives(for template: WeeklyTemplate, exercises: [ExerciseRecord], filter: ExerciseFilter) -> [String: [String]] {
        let byID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var result: [String: [String]] = [:]
        for item in template.days.flatMap(\.items) where item.role == .main && result[item.exerciseID] == nil {
            guard let original = byID[item.exerciseID] else { continue }
            result[item.exerciseID] = AlternativeFinder.planAlternatives(for: original, role: .main, in: exercises, filter: filter)
        }
        return result
    }
}

