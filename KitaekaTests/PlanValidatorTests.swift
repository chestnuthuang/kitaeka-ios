import Foundation
import Testing
@testable import Kitaeka

/// A valid beginner week on the demo seed: 30 minutes on weekdays, Wednesday off, main cardio every training day.
enum PlanFixtures {
    /// SPEC §7.2 30-minute layout: 5 min warm-up, 3 × (2 × 12), 10 min cardio, 4 min cool-down = 1728 s.
    static let upperDay = WeeklyTemplate.Day(weekday: 1, dayType: .training, title: "上半身", items: [
        cardio("treadmill_walk", .warmup, minutes: 5, .light),
        item("chest_press"),
        item("lat_pulldown"),
        item("seated_row_machine"),
        cardio("rowing", .main, minutes: 10, .moderate, transition: 30),
        cardio("stationary_bike", .cooldown, minutes: 4, .light),
    ])

    static let lowerDay = WeeklyTemplate.Day(weekday: 2, dayType: .training, title: "下半身", items: [
        cardio("stationary_bike", .warmup, minutes: 5, .light),
        item("leg_press"),
        item("bodyweight_squat"),
        cardio("elliptical", .main, minutes: 10, .moderate, transition: 30),
        cardio("treadmill_walk", .cooldown, minutes: 4, .light),
    ])

    static func rest(_ weekday: ISOWeekday) -> WeeklyTemplate.Day {
        WeeklyTemplate.Day(weekday: weekday, dayType: .rest, title: "休息", items: [])
    }

    static func on(_ day: WeeklyTemplate.Day, _ weekday: ISOWeekday) -> WeeklyTemplate.Day {
        var day = day
        day.weekday = weekday
        return day
    }

    /// Mon upper, Tue lower, Thu upper, Sat lower.
    static var week: WeeklyTemplate {
        WeeklyTemplate(schemaVersion: 1, summary: "示範", days: [
            upperDay, lowerDay, rest(3), on(upperDay, 4), rest(5), on(lowerDay, 6), rest(7),
        ])
    }

    static var constraints: ConstraintsSnapshot {
        ConstraintsSnapshot(
            monthKey: "2026-12", rawText: "平日 30 分鐘，週末 60 分鐘，週三休息",
            goals: [.habit], weekdayTimeLimits: [30, 30, 0, 30, 30, 60, 60],
            excludedExerciseIDs: [], excludedEquipmentIDs: [], excludedTags: [], requiredRestDays: [3],
            cardioMode: .required, cardioFrequency: .every, professionalRestrictions: ""
        )
    }

    static let allEquipment: Set = [
        "treadmill", "stationary_bike", "elliptical", "rowing_machine", "leg_press_machine", "chest_press_machine",
        "lat_pulldown_machine", "seated_row_machine", "dumbbell", "bench", "resistance_band",
    ]

    /// The seed as if nobody had reviewed it.
    static var unreviewed: [ExerciseRecord] {
        try! SeedImporter.loadBundled().exercises.items.map {
            var record = $0
            record.reviewStatus = .unverified
            record.tagsReviewed = false
            return record
        }
    }

    static func context(
        constraints: ConstraintsSnapshot = constraints,
        equipment: Set<String> = allEquipment,
        requireReviewed: Bool = false,
        exercises: [ExerciseRecord]? = nil
    ) throws -> PlanValidationContext {
        let records = try exercises ?? SeedImporter.loadBundled().exercises.items
        return PlanValidationContext(
            exercises: Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) }),
            availableEquipmentIDs: equipment,
            constraints: constraints,
            experience: .beginner,
            policy: try TrainingPolicy.loadBundled(),
            requireReviewed: requireReviewed,
            hasWeightHistory: false
        )
    }
}

struct PlanValidatorTests {
    private func errors(_ template: WeeklyTemplate = PlanFixtures.week, _ context: PlanValidationContext? = nil) throws -> [PlanValidationError] {
        PlanValidator.validate(template, context: try context ?? PlanFixtures.context())
    }

    private func editing(_ weekday: ISOWeekday, _ change: (inout WeeklyTemplate.Day) -> Void) -> WeeklyTemplate {
        var template = PlanFixtures.week
        let index = template.days.firstIndex { $0.weekday == weekday }!
        change(&template.days[index])
        return template
    }

    @Test func validWeekPasses() throws {
        #expect(try errors() == [])
    }

    @Test func policyFileLoads() throws {
        let policy = try TrainingPolicy.loadBundled()
        #expect(policy.level(for: .beginner).maxTrainingDaysPerWeek == 4)
        #expect(policy.level(for: .advanced) == policy.level(for: .intermediate))
    }

    // MARK: Structure

    @Test func unsupportedSchemaVersion() throws {
        var template = PlanFixtures.week
        template.schemaVersion = 2
        #expect(try errors(template) == [.unsupportedSchemaVersion(2)])
    }

    @Test func missingAndDuplicateWeekdays() throws {
        var template = PlanFixtures.week
        template.days.removeLast()
        template.days.append(PlanFixtures.rest(6))
        let found = try errors(template)
        #expect(found.contains(.missingWeekday(7)))
        #expect(found.contains(.duplicateWeekday(6)))
    }

    @Test func restDayWithItemsAndEmptyTrainingDay() throws {
        let withItems = editing(3) { $0.items = [item("chest_press")] }
        #expect(try errors(withItems).contains(.restDayHasItems(3)))
        let empty = editing(1) { $0.items = [] }
        #expect(try errors(empty).contains(.emptyTrainingDay(1)))
    }

    @Test func trainingOnRequiredRestDay() throws {
        let template = editing(3) { $0 = PlanFixtures.on(PlanFixtures.lowerDay, 3) }
        #expect(try errors(template).contains(.trainingOnRestDay(3)))
    }

    @Test func tooManyTrainingDaysForBeginner() throws {
        let template = editing(7) { $0 = PlanFixtures.on(PlanFixtures.upperDay, 7) }
        #expect(try errors(template).contains(.tooManyTrainingDays(count: 5, max: 4)))
    }

    // MARK: Exercises

    @Test func unknownExerciseIsRejected() throws {
        let template = editing(1) { $0.items[1].exerciseID = "made_up_press" }
        #expect(try errors(template).contains(.exerciseNotAllowed(1, "made_up_press")))
    }

    @Test func excludedExerciseIsRejected() throws {
        var constraints = PlanFixtures.constraints
        constraints.excludedExerciseIDs = ["leg_press"]
        #expect(try errors(PlanFixtures.week, PlanFixtures.context(constraints: constraints)).contains(.excludedExercise(2, "leg_press")))
    }

    @Test func excludedEquipmentIsRejected() throws {
        var constraints = PlanFixtures.constraints
        constraints.excludedEquipmentIDs = ["rowing_machine"]
        let found = try errors(PlanFixtures.week, PlanFixtures.context(constraints: constraints))
        #expect(found.contains(.excludedEquipment(1, "rowing", equipmentID: "rowing_machine")))
    }

    @Test func missingEquipmentAtLocationIsRejected() throws {
        var equipment = PlanFixtures.allEquipment
        equipment.remove("leg_press_machine")
        let found = try errors(PlanFixtures.week, PlanFixtures.context(equipment: equipment))
        #expect(found.contains(.equipmentUnavailable(2, "leg_press", equipmentID: "leg_press_machine")))
    }

    @Test func bodyweightIsAlwaysAvailable() throws {
        #expect(try errors(PlanFixtures.week, PlanFixtures.context(equipment: PlanFixtures.allEquipment)) == [])
    }

    @Test func unreviewedExercisesBlockedInRealMode() throws {
        let found = try errors(PlanFixtures.week, PlanFixtures.context(requireReviewed: true, exercises: PlanFixtures.unreviewed))
        #expect(found.contains(.exerciseNotReviewed(1, "chest_press")))
        #expect(found.contains(.tagsNotReviewed(1, "chest_press")))
    }

    @Test func reviewedExercisesPassRealMode() throws {
        let reviewed = try SeedImporter.loadBundled().exercises.items.map {
            var record = $0
            record.reviewStatus = .reviewed
            record.tagsReviewed = true
            return record
        }
        #expect(try errors(PlanFixtures.week, PlanFixtures.context(requireReviewed: true, exercises: reviewed)) == [])
    }

    /// Unreviewed tags are not treated as safe when the month excludes tags (e.g. an injury).
    @Test func excludedTagsNeedReviewedTags() throws {
        var constraints = PlanFixtures.constraints
        constraints.excludedTags = [.impact]
        let found = try errors(PlanFixtures.week, PlanFixtures.context(constraints: constraints, exercises: PlanFixtures.unreviewed))
        #expect(found.contains(.tagsNotReviewed(1, "chest_press")))
    }

    @Test func excludedTagIsRejected() throws {
        var constraints = PlanFixtures.constraints
        constraints.excludedTags = [.kneeLoad]
        let found = try errors(PlanFixtures.week, PlanFixtures.context(constraints: constraints))
        #expect(found.contains(.excludedTag(2, "leg_press", .kneeLoad)))
    }

    @Test func roleAndTrackingModeMustMatch() throws {
        let template = editing(1) {
            $0.items[0] = cardio("treadmill_run", .warmup, minutes: 5, .light)
            $0.items[1].trackingMode = .time
        }
        let found = try errors(template)
        #expect(found.contains(.roleNotAllowed(1, "treadmill_run", .warmup)))
        #expect(found.contains(.trackingModeMismatch(1, "chest_press")))
    }

    @Test func numbersMustBePositiveAndConsistent() throws {
        let template = editing(1) {
            $0.items[1].sets = 0
            $0.items[2].durationSeconds = 30
            $0.items[3].restSeconds = -1
        }
        let found = try errors(template)
        #expect(found.contains(.invalidNumbers(1, "chest_press")))
        #expect(found.contains(.invalidNumbers(1, "lat_pulldown")))
        #expect(found.contains(.invalidNumbers(1, "seated_row_machine")))
    }

    @Test func intensityOnlyForCardio() throws {
        let template = editing(1) {
            $0.items[1].intensity = .moderate
            $0.items[4].intensity = nil
        }
        let found = try errors(template)
        #expect(found.contains(.intensityMismatch(1, "chest_press")))
        #expect(found.contains(.intensityMismatch(1, "rowing")))
    }

    @Test func noSuggestedWeightWithoutHistory() throws {
        let template = editing(1) { $0.items[1].suggestedWeightKg = 20 }
        #expect(try errors(template).contains(.suggestedWeightWithoutHistory(1, "chest_press")))
    }

    // MARK: Policy

    @Test func setsRepsAndRestFollowPolicy() throws {
        let template = editing(1) {
            $0.items[1].sets = 4
            $0.items[2].reps = 20
            $0.items[3].restSeconds = 300
        }
        let found = try errors(template)
        #expect(found.contains(.setsOutOfRange(1, "chest_press", sets: 4)))
        #expect(found.contains(.repsOutOfRange(1, "lat_pulldown", reps: 20)))
        #expect(found.contains(.restOutOfRange(1, "seated_row_machine", seconds: 300)))
    }

    @Test func beginnerCardioLimits() throws {
        let template = editing(1) { $0.items[4] = cardio("rowing", .main, minutes: 10, .vigorous, transition: 30) }
        #expect(try errors(template).contains(.cardioIntensityNotAllowed(1, "rowing", .vigorous)))
        let tooShort = editing(1) { $0.items[4] = cardio("rowing", .main, minutes: 5, .moderate, transition: 30) }
        #expect(try errors(tooShort).contains(.cardioDurationOutOfRange(1, "rowing", minutes: 5)))
    }

    @Test func tooManyMainExercises() throws {
        let template = editing(6) {
            $0.items.insert(contentsOf: Array(repeating: item("bodyweight_squat", sets: 1), count: 5), at: 1)
        }
        #expect(try errors(template).contains(.tooManyMainExercises(6, count: 8, max: 6)))
    }

    @Test func weeklySetsPerPrimaryMuscle() throws {
        // lats: lat pulldown 3 + seated row 3, twice a week = 12 > 10
        let template = editing(1) {
            $0.items[2].sets = 3
            $0.items[3].sets = 3
        }
        var week = template
        week.days[3] = PlanFixtures.on(template.days[0], 4)
        #expect(try errors(week).contains(.weeklyMuscleSetsExceeded(.lats, sets: 12, max: 10)))
    }

    @Test func samePrimaryMuscleNotOnConsecutiveDaysIncludingSundayToMonday() throws {
        let tuesday = editing(2) { $0 = PlanFixtures.on(PlanFixtures.upperDay, 2) }
        #expect(try errors(tuesday).contains(.consecutiveDaysSameMuscle(.chest, 1, 2)))

        var wrap = PlanFixtures.week
        wrap.days[3] = PlanFixtures.rest(4)
        wrap.days[6] = PlanFixtures.on(PlanFixtures.upperDay, 7)
        #expect(try errors(wrap).contains(.consecutiveDaysSameMuscle(.chest, 7, 1)))
    }

    @Test func warmupAndCooldownMinimums() throws {
        let template = editing(1) {
            $0.items[0] = cardio("treadmill_walk", .warmup, minutes: 3, .light)
            $0.items[5] = cardio("stationary_bike", .cooldown, minutes: 2, .light)
        }
        let found = try errors(template)
        #expect(found.contains(.warmupTooShort(1, seconds: 180)))
        #expect(found.contains(.cooldownTooShort(1, seconds: 120)))
    }

    // MARK: Time

    @Test func thirtyMinuteLimitIncludesRestAndTransitions() throws {
        // 1728 s + another 2 × 12 (186 s) = 1914 s > 1800 s
        let template = editing(1) { $0.items.insert(item("dumbbell_bench_press"), at: 4) }
        #expect(try errors(template).contains(.overTimeLimit(1, seconds: 1914, limitSeconds: 1800)))
    }

    @Test func perSideItemsCountBothSides() throws {
        // One-arm row 2 × 12 per side: 2 × 12 × 4 × 2 + 60 + 30 = 282 s instead of 186 s → 1824 s.
        let template = editing(1) { $0.items[3] = item("dumbbell_row") }
        #expect(try errors(template).contains(.overTimeLimit(1, seconds: 1824, limitSeconds: 1800)))
    }

    // MARK: Cardio frequency (SPEC §7.2)

    private func constraints(_ mode: CardioMode, _ frequency: CardioFrequency?) -> ConstraintsSnapshot {
        var constraints = PlanFixtures.constraints
        constraints.cardioMode = mode
        constraints.cardioFrequency = frequency
        return constraints
    }

    /// The fixture week without main cardio on the given weekdays.
    private func week(withoutCardioOn weekdays: Set<ISOWeekday>) -> WeeklyTemplate {
        var template = PlanFixtures.week
        for index in template.days.indices where weekdays.contains(template.days[index].weekday) {
            template.days[index].items.removeAll { $0.role == .main && ["rowing", "elliptical"].contains($0.exerciseID) }
        }
        return template
    }

    @Test func requiredEveryNeedsCardioOnEachTrainingDay() throws {
        let context = try PlanFixtures.context(constraints: constraints(.required, .every))
        #expect(PlanValidator.validate(PlanFixtures.week, context: context) == [])
        #expect(PlanValidator.validate(week(withoutCardioOn: [4]), context: context) == [.cardioRequiredMissing(4)])
    }

    @Test func requiredTwiceNeedsTwoDays() throws {
        let context = try PlanFixtures.context(constraints: constraints(.required, .twice))
        #expect(PlanValidator.validate(week(withoutCardioOn: [1, 2]), context: context) == [])
        #expect(PlanValidator.validate(week(withoutCardioOn: [1, 2, 4]), context: context) == [.cardioTooFewDays(count: 1, required: 2)])
    }

    @Test func requiredTwiceWithOneTrainingDayMeansThatDay() throws {
        var template = PlanFixtures.week
        for index in template.days.indices where template.days[index].weekday != 1 {
            template.days[index] = PlanFixtures.rest(template.days[index].weekday)
        }
        let context = try PlanFixtures.context(constraints: constraints(.required, .twice))
        #expect(PlanValidator.validate(template, context: context) == [])
        template.days[0].items.remove(at: 4)
        #expect(PlanValidator.validate(template, context: context) == [.cardioTooFewDays(count: 0, required: 1)])
    }

    @Test func requiredWithoutFrequencyIsRejected() throws {
        let context = try PlanFixtures.context(constraints: constraints(.required, nil))
        #expect(PlanValidator.validate(PlanFixtures.week, context: context) == [.cardioFrequencyMissing])
    }

    @Test func optionalPassesWithOrWithoutCardio() throws {
        let context = try PlanFixtures.context(constraints: constraints(.optional, .every))
        #expect(PlanValidator.validate(PlanFixtures.week, context: context) == [])
        #expect(PlanValidator.validate(week(withoutCardioOn: [1, 2, 4, 6]), context: context) == [])
    }

    @Test func noneRejectsMainCardioButAllowsWarmupCardio() throws {
        let context = try PlanFixtures.context(constraints: constraints(.none, nil))
        #expect(PlanValidator.validate(week(withoutCardioOn: [1, 2, 4, 6]), context: context) == [])
        #expect(PlanValidator.validate(week(withoutCardioOn: [1, 2, 4]), context: context) == [.cardioNotWanted(6)])
    }

    /// SPEC §13.2: a 30-minute day fits main cardio.
    @Test func thirtyMinutesFitsMainCardio() throws {
        let context = try PlanFixtures.context(constraints: constraints(.required, .every))
        let errors = PlanValidator.validate(PlanFixtures.week, context: context)
        #expect(!errors.contains { if case .overTimeLimit = $0 { true } else { false } })
    }
}
