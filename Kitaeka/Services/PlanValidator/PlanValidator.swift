import Foundation

/// Everything a template is checked against. `exercises` is the allowlist already filtered for the default
/// location; the validator still re-checks each rule so a bad allowlist cannot slip through.
struct PlanValidationContext: Sendable {
    var exercises: [String: ExerciseRecord]
    var availableEquipmentIDs: Set<String>
    var constraints: ConstraintsSnapshot
    var experience: Experience
    var policy: TrainingPolicy
    /// Real mode: only reviewed exercises with reviewed tags (SPEC §7 檢核門檻). Demo mode may relax this.
    var requireReviewed: Bool
    /// Without the user's own weight history the template may not suggest weights (SPEC §8.5).
    var hasWeightHistory: Bool
}

enum PlanValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case invalidWeekday(Int)
    case duplicateWeekday(ISOWeekday)
    case missingWeekday(ISOWeekday)
    case emptyTrainingDay(ISOWeekday)
    case restDayHasItems(ISOWeekday)
    case trainingOnRestDay(ISOWeekday)
    case tooManyTrainingDays(count: Int, max: Int)
    case exerciseNotAllowed(ISOWeekday, String)
    case exerciseNotReviewed(ISOWeekday, String)
    case tagsNotReviewed(ISOWeekday, String)
    case equipmentUnavailable(ISOWeekday, String, equipmentID: String)
    case excludedExercise(ISOWeekday, String)
    case excludedEquipment(ISOWeekday, String, equipmentID: String)
    case excludedTag(ISOWeekday, String, RestrictionTag)
    case roleNotAllowed(ISOWeekday, String, ExerciseRole)
    case trackingModeMismatch(ISOWeekday, String)
    case invalidNumbers(ISOWeekday, String)
    case intensityMismatch(ISOWeekday, String)
    case suggestedWeightWithoutHistory(ISOWeekday, String)
    case setsOutOfRange(ISOWeekday, String, sets: Int)
    case repsOutOfRange(ISOWeekday, String, reps: Int)
    case restOutOfRange(ISOWeekday, String, seconds: Int)
    case cardioDurationOutOfRange(ISOWeekday, String, minutes: Int)
    case cardioIntensityNotAllowed(ISOWeekday, String, Intensity)
    case cardioFrequencyMissing
    case cardioRequiredMissing(ISOWeekday)
    case cardioTooFewDays(count: Int, required: Int)
    case cardioNotWanted(ISOWeekday)
    case tooManyMainExercises(ISOWeekday, count: Int, max: Int)
    case weeklyMuscleSetsExceeded(Muscle, sets: Int, max: Int)
    case consecutiveDaysSameMuscle(Muscle, ISOWeekday, ISOWeekday)
    case warmupTooShort(ISOWeekday, seconds: Int)
    case cooldownTooShort(ISOWeekday, seconds: Int)
    case overTimeLimit(ISOWeekday, seconds: Int, limitSeconds: Int)

    /// Shown to the user and sent back to the planner for its one correction attempt (SPEC §8.3).
    var message: String {
        switch self {
        case .unsupportedSchemaVersion(let version): "不支援的 schemaVersion \(version)"
        case .invalidWeekday(let weekday): "weekday \(weekday) 不在 1–7"
        case .duplicateWeekday(let weekday): "週\(weekday) 出現不只一次"
        case .missingWeekday(let weekday): "缺少週\(weekday)"
        case .emptyTrainingDay(let weekday): "週\(weekday) 是訓練日但沒有動作"
        case .restDayHasItems(let weekday): "週\(weekday) 是休息日卻有動作"
        case .trainingOnRestDay(let weekday): "週\(weekday) 必須休息"
        case .tooManyTrainingDays(let count, let max): "每週訓練 \(count) 天，上限 \(max) 天"
        case .exerciseNotAllowed(let weekday, let id): "週\(weekday)：\(id) 不在可用動作清單"
        case .exerciseNotReviewed(let weekday, let id): "週\(weekday)：\(id) 尚未檢核"
        case .tagsNotReviewed(let weekday, let id): "週\(weekday)：\(id) 的限制標籤尚未檢核，不能當作安全"
        case .equipmentUnavailable(let weekday, let id, let equipmentID): "週\(weekday)：\(id) 需要的器材 \(equipmentID) 不可用"
        case .excludedExercise(let weekday, let id): "週\(weekday)：\(id) 已被排除"
        case .excludedEquipment(let weekday, let id, let equipmentID): "週\(weekday)：\(id) 使用已排除的器材 \(equipmentID)"
        case .excludedTag(let weekday, let id, let tag): "週\(weekday)：\(id) 含已排除的標籤 \(tag.rawValue)"
        case .roleNotAllowed(let weekday, let id, let role): "週\(weekday)：\(id) 不能當 \(role.rawValue)"
        case .trackingModeMismatch(let weekday, let id): "週\(weekday)：\(id) 的 trackingMode 與動作資料不符"
        case .invalidNumbers(let weekday, let id): "週\(weekday)：\(id) 的組數、次數、秒數或休息不正確"
        case .intensityMismatch(let weekday, let id): "週\(weekday)：\(id) 的 intensity 只能也必須用在有氧"
        case .suggestedWeightWithoutHistory(let weekday, let id): "週\(weekday)：\(id) 沒有歷史重量，suggestedWeightKg 必須為 null"
        case .setsOutOfRange(let weekday, let id, let sets): "週\(weekday)：\(id) 的 \(sets) 組超出政策範圍"
        case .repsOutOfRange(let weekday, let id, let reps): "週\(weekday)：\(id) 的 \(reps) 下超出政策範圍"
        case .restOutOfRange(let weekday, let id, let seconds): "週\(weekday)：\(id) 休息 \(seconds) 秒超出政策範圍"
        case .cardioDurationOutOfRange(let weekday, let id, let minutes): "週\(weekday)：有氧 \(id) \(minutes) 分鐘超出政策範圍"
        case .cardioIntensityNotAllowed(let weekday, let id, let intensity): "週\(weekday)：有氧 \(id) 不能用 \(intensity.rawValue) 強度"
        case .cardioFrequencyMissing: "有氧設為一定要排，但沒有指定頻率"
        case .cardioRequiredMissing(let weekday): "週\(weekday) 應排主項有氧"
        case .cardioTooFewDays(let count, let required): "主項有氧只有 \(count) 天，至少要 \(required) 天"
        case .cardioNotWanted(let weekday): "週\(weekday) 排了主項有氧，但這個月不排"
        case .tooManyMainExercises(let weekday, let count, let max): "週\(weekday) 有 \(count) 個主項，上限 \(max)"
        case .weeklyMuscleSetsExceeded(let muscle, let sets, let max): "\(muscle.rawValue) 每週 \(sets) 組，上限 \(max)"
        case .consecutiveDaysSameMuscle(let muscle, let first, let second): "週\(first) 與週\(second) 連續練 \(muscle.rawValue)"
        case .warmupTooShort(let weekday, let seconds): "週\(weekday) 暖身只有 \(seconds) 秒"
        case .cooldownTooShort(let weekday, let seconds): "週\(weekday) 收操只有 \(seconds) 秒"
        case .overTimeLimit(let weekday, let seconds, let limit): "週\(weekday) 需要 \(seconds) 秒，超過上限 \(limit) 秒"
        }
    }
}

/// Local checks on a planner template (SPEC §8.6). Returns every problem found; empty means valid.
/// Hard limits are never relaxed to make a template pass.
enum PlanValidator {
    static func validate(_ template: WeeklyTemplate, context: PlanValidationContext) -> [PlanValidationError] {
        guard template.schemaVersion == WeeklyTemplate.supportedSchemaVersion else {
            return [.unsupportedSchemaVersion(template.schemaVersion)]
        }
        var errors = weekdayErrors(template)
        let level = context.policy.level(for: context.experience)
        let trainingDays = template.days.filter { $0.dayType == .training && (1...7).contains($0.weekday) }

        for day in template.days where (1...7).contains(day.weekday) {
            errors += dayErrors(day, context: context, level: level)
        }
        if trainingDays.count > level.maxTrainingDaysPerWeek {
            errors.append(.tooManyTrainingDays(count: trainingDays.count, max: level.maxTrainingDaysPerWeek))
        }
        errors += cardioFrequencyErrors(trainingDays, context: context)
        errors += muscleErrors(trainingDays, context: context, level: level)
        return errors
    }

    private static func weekdayErrors(_ template: WeeklyTemplate) -> [PlanValidationError] {
        var errors: [PlanValidationError] = []
        var seen = Set<Int>()
        for day in template.days {
            if !(1...7).contains(day.weekday) {
                errors.append(.invalidWeekday(day.weekday))
            } else if !seen.insert(day.weekday).inserted {
                errors.append(.duplicateWeekday(day.weekday))
            }
        }
        errors += (1...7).filter { !seen.contains($0) }.map { .missingWeekday($0) }
        return errors
    }

    private static func dayErrors(
        _ day: WeeklyTemplate.Day,
        context: PlanValidationContext,
        level: TrainingPolicy.Level
    ) -> [PlanValidationError] {
        let weekday = day.weekday
        let constraints = context.constraints
        guard day.dayType == .training else {
            return day.items.isEmpty ? [] : [.restDayHasItems(weekday)]
        }
        guard !day.items.isEmpty else { return [.emptyTrainingDay(weekday)] }

        var errors: [PlanValidationError] = []
        let limitSeconds = constraints.timeLimitMinutes(for: weekday) * 60
        if constraints.requiredRestDays.contains(weekday) || limitSeconds == 0 {
            errors.append(.trainingOnRestDay(weekday))
        }

        var itemsValid = true
        for item in day.items {
            let itemErrors = itemErrors(item, weekday: weekday, context: context, level: level)
            if !itemErrors.isEmpty { itemsValid = false }
            errors += itemErrors
        }

        let mainCount = day.items.filter { $0.role == .main }.count
        if mainCount > level.maxMainExercisesPerDay {
            errors.append(.tooManyMainExercises(weekday, count: mainCount, max: level.maxMainExercisesPerDay))
        }

        // Durations are only meaningful once every item is well formed.
        guard itemsValid else { return errors }
        let planned = day.items.enumerated().map { $1.planned(order: $0) }
        let isPerSide = { (id: String) in context.exercises[id]?.isPerSide ?? false }
        let workSeconds = { (role: ExerciseRole) in
            planned.filter { $0.role == role }.reduce(0) {
                $0 + (WorkoutTimeEstimator.seconds(for: $1, isPerSide: isPerSide($1.exerciseID)) ?? 0) - $1.transitionSeconds
            }
        }
        let warmup = workSeconds(.warmup)
        if warmup < context.policy.minWarmupMinutes * 60 {
            errors.append(.warmupTooShort(weekday, seconds: warmup))
        }
        let cooldown = workSeconds(.cooldown)
        if cooldown < context.policy.minCooldownMinutes * 60 {
            errors.append(.cooldownTooShort(weekday, seconds: cooldown))
        }
        if let total = WorkoutTimeEstimator.seconds(for: planned, isPerSide: isPerSide), total > limitSeconds {
            errors.append(.overTimeLimit(weekday, seconds: total, limitSeconds: limitSeconds))
        }
        return errors
    }

    private static func itemErrors(
        _ item: WeeklyTemplate.Item,
        weekday: ISOWeekday,
        context: PlanValidationContext,
        level: TrainingPolicy.Level
    ) -> [PlanValidationError] {
        let id = item.exerciseID
        guard let exercise = context.exercises[id] else { return [.exerciseNotAllowed(weekday, id)] }
        let constraints = context.constraints
        var errors: [PlanValidationError] = []

        if context.requireReviewed, exercise.reviewStatus != .reviewed {
            errors.append(.exerciseNotReviewed(weekday, id))
        }
        if (context.requireReviewed || !constraints.excludedTags.isEmpty), !exercise.tagsReviewed {
            errors.append(.tagsNotReviewed(weekday, id))
        }
        if constraints.excludedExerciseIDs.contains(id) {
            errors.append(.excludedExercise(weekday, id))
        }
        for equipmentID in exercise.equipmentIDs {
            if constraints.excludedEquipmentIDs.contains(equipmentID) {
                errors.append(.excludedEquipment(weekday, id, equipmentID: equipmentID))
            } else if equipmentID != Equipment.bodyweightID, !context.availableEquipmentIDs.contains(equipmentID) {
                errors.append(.equipmentUnavailable(weekday, id, equipmentID: equipmentID))
            }
        }
        for tag in exercise.restrictionTags where constraints.excludedTags.contains(tag) {
            errors.append(.excludedTag(weekday, id, tag))
        }
        if !exercise.allowedRoles.contains(item.role) {
            errors.append(.roleNotAllowed(weekday, id, item.role))
        }
        if item.trackingMode != exercise.trackingMode {
            errors.append(.trackingModeMismatch(weekday, id))
        }
        if !numbersAreValid(item) {
            errors.append(.invalidNumbers(weekday, id))
        }
        if (exercise.category == .cardio) != (item.intensity != nil) {
            errors.append(.intensityMismatch(weekday, id))
        }
        if let weight = item.suggestedWeightKg {
            if !context.hasWeightHistory {
                errors.append(.suggestedWeightWithoutHistory(weekday, id))
            } else if !(weight.isFinite && weight > 0) {
                errors.append(.invalidNumbers(weekday, id))
            }
        }

        switch exercise.category {
        case .strength:
            if !level.setsPerExercise.contains(item.sets) {
                errors.append(.setsOutOfRange(weekday, id, sets: item.sets))
            }
            if let reps = item.reps, !level.repsPerSet.contains(reps) {
                errors.append(.repsOutOfRange(weekday, id, reps: reps))
            }
            if item.sets > 1, !level.restSeconds.contains(item.restSeconds) {
                errors.append(.restOutOfRange(weekday, id, seconds: item.restSeconds))
            }
        case .cardio:
            if item.sets != 1 {
                errors.append(.invalidNumbers(weekday, id))
            }
            if item.role == .main {
                if let duration = item.durationSeconds {
                    let range = level.cardioMainMinutes
                    if !(range.min * 60...range.max * 60).contains(duration) {
                        errors.append(.cardioDurationOutOfRange(weekday, id, minutes: duration / 60))
                    }
                }
                if let intensity = item.intensity, !level.cardioMainIntensities.contains(intensity) {
                    errors.append(.cardioIntensityNotAllowed(weekday, id, intensity))
                }
            }
        case .mobility:
            break
        }
        return errors
    }

    /// Positive, consistent with the tracking mode; rest and transition non-negative.
    private static func numbersAreValid(_ item: WeeklyTemplate.Item) -> Bool {
        guard item.sets > 0, item.restSeconds >= 0, item.transitionSeconds >= 0 else { return false }
        switch item.trackingMode {
        case .reps:
            guard let reps = item.reps, reps > 0, let repSeconds = item.estimatedRepSeconds, repSeconds > 0 else { return false }
            return item.durationSeconds == nil
        case .time:
            guard let duration = item.durationSeconds, duration > 0 else { return false }
            return item.reps == nil && item.estimatedRepSeconds == nil
        }
    }

    /// Main cardio counts; warm-up and cool-down cardio do not (SPEC §7.2).
    private static func cardioFrequencyErrors(
        _ trainingDays: [WeeklyTemplate.Day],
        context: PlanValidationContext
    ) -> [PlanValidationError] {
        let hasMainCardio = { (day: WeeklyTemplate.Day) in
            day.items.contains { $0.role == .main && context.exercises[$0.exerciseID]?.category == .cardio }
        }
        let cardioDays = trainingDays.filter(hasMainCardio)

        switch context.constraints.cardioMode {
        case .none:
            return cardioDays.map { .cardioNotWanted($0.weekday) }
        case .optional:
            return []
        case .required:
            switch context.constraints.cardioFrequency {
            case nil:
                return [.cardioFrequencyMissing]
            case .every:
                return trainingDays.filter { !hasMainCardio($0) }.map { .cardioRequiredMissing($0.weekday) }
            case .twice:
                // Fewer than two training days: every training day.
                let required = min(2, trainingDays.count)
                return cardioDays.count < required ? [.cardioTooFewDays(count: cardioDays.count, required: required)] : []
            }
        }
    }

    /// Direct sets per primary muscle per week, and no primary muscle on consecutive days. Strength only.
    private static func muscleErrors(
        _ trainingDays: [WeeklyTemplate.Day],
        context: PlanValidationContext,
        level: TrainingPolicy.Level
    ) -> [PlanValidationError] {
        var errors: [PlanValidationError] = []
        var weeklySets: [Muscle: Int] = [:]
        var musclesByWeekday: [ISOWeekday: Set<Muscle>] = [:]
        for day in trainingDays {
            for item in day.items {
                guard let exercise = context.exercises[item.exerciseID], exercise.category == .strength else { continue }
                for muscle in exercise.primaryMuscles {
                    weeklySets[muscle, default: 0] += item.sets
                    musclesByWeekday[day.weekday, default: []].insert(muscle)
                }
            }
        }
        for muscle in Muscle.allCases {
            if let sets = weeklySets[muscle], sets > level.maxWeeklyDirectSetsPerPrimaryMuscle {
                errors.append(.weeklyMuscleSetsExceeded(muscle, sets: sets, max: level.maxWeeklyDirectSetsPerPrimaryMuscle))
            }
        }

        guard context.policy.noSamePrimaryMuscleOnConsecutiveDays else { return errors }
        let lastWeekday = context.policy.sundayToMondayIsConsecutive ? 7 : 6
        for weekday in 1...lastWeekday {
            let next = weekday % 7 + 1
            let shared = (musclesByWeekday[weekday] ?? []).intersection(musclesByWeekday[next] ?? [])
            for muscle in Muscle.allCases where shared.contains(muscle) {
                errors.append(.consecutiveDaysSameMuscle(muscle, weekday, next))
            }
        }
        return errors
    }
}
