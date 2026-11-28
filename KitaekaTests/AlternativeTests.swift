import Foundation
import SwiftData
import Testing
@testable import Kitaeka

struct AlternativeFinderTests {
    private let exercises = try! SeedImporter.loadBundled().exercises.items
    private let demo = ExerciseFilter(constraints: nil, requireReviewed: false)
    private let allEquipment = try! SeedImporter.loadBundled().equipment.items.map(\.id)

    private func exercise(_ id: String) -> ExerciseRecord {
        exercises.first { $0.id == id }!
    }

    private func equipment(_ template: GymTemplate) -> Set<String> {
        TrainingLocation(gymID: nil, name: "", equipmentIDs: template.equipmentIDs(allEquipment: allEquipment)).equipment
    }

    @Test func candidatesShareMovementPatternAndPrimaryMuscle() {
        let ids = AlternativeFinder.candidates(for: exercise("chest_press"), role: .main, in: exercises, filter: demo).map(\.id)
        #expect(Set(ids) == ["dumbbell_bench_press", "push_up", "incline_push_up", "band_chest_press"])
        let pulls = AlternativeFinder.candidates(for: exercise("lat_pulldown"), role: .main, in: exercises, filter: demo).map(\.id)
        #expect(pulls == ["band_lat_pulldown"])
    }

    @Test func storedAlternativesCoverDumbbellOrBandThenBodyweight() {
        // Dumbbell before band, then bodyweight (a bench alone counts as bodyweight), then the next closest.
        #expect(AlternativeFinder.planAlternatives(for: exercise("chest_press"), role: .main, in: exercises, filter: demo) == ["dumbbell_bench_press", "incline_push_up", "push_up"])
        #expect(AlternativeFinder.planAlternatives(for: exercise("leg_press"), role: .main, in: exercises, filter: demo) == ["goblet_squat", "bodyweight_squat", "wall_sit"])
        // Vertical pull has no bodyweight version in the seed: none is invented (SPEC §8.9).
        #expect(AlternativeFinder.planAlternatives(for: exercise("lat_pulldown"), role: .main, in: exercises, filter: demo) == ["band_lat_pulldown"])
    }

    @Test func cardioSwapsForOtherCardioAllowedInTheRole() {
        let main = AlternativeFinder.candidates(for: exercise("rowing"), role: .main, in: exercises, filter: demo).map(\.id)
        #expect(Set(main) == ["treadmill_walk", "treadmill_run", "stationary_bike", "elliptical", "jog_in_place"])
        let warmup = AlternativeFinder.candidates(for: exercise("treadmill_walk"), role: .warmup, in: exercises, filter: demo).map(\.id)
        #expect(!warmup.contains("treadmill_run"))
    }

    @Test func hardLimitsAreNeverRelaxed() {
        var constraints = PlanFixtures.constraints
        constraints.excludedExerciseIDs = ["push_up"]
        constraints.excludedEquipmentIDs = ["dumbbell"]
        let filter = ExerciseFilter(constraints: constraints, requireReviewed: false)
        let ids = Set(AlternativeFinder.candidates(for: exercise("chest_press"), role: .main, in: exercises, filter: filter).map(\.id))
        #expect(ids == ["band_chest_press", "incline_push_up"])
    }

    @Test func excludedImpactRemovesRunningAndUnreviewedTags() {
        var reviewed = exercises.map { record -> ExerciseRecord in
            var record = record
            record.tagsReviewed = true
            return record
        }
        var constraints = PlanFixtures.constraints
        constraints.excludedTags = [.impact]
        let filter = ExerciseFilter(constraints: constraints, requireReviewed: false)
        let rowing = reviewed.first { $0.id == "rowing" }!
        let ids = Set(AlternativeFinder.candidates(for: rowing, role: .main, in: reviewed, filter: filter).map(\.id))
        #expect(!ids.contains("treadmill_run"))
        #expect(!ids.contains("jog_in_place"))
        #expect(ids.contains("stationary_bike"))
        // Tags not reviewed are not assumed safe.
        reviewed[reviewed.firstIndex { $0.id == "stationary_bike" }!].tagsReviewed = false
        #expect(!AlternativeFinder.candidates(for: rowing, role: .main, in: reviewed, filter: filter).map(\.id).contains("stationary_bike"))
    }

    @Test func realModeOnlySuggestsReviewed() {
        let filter = ExerciseFilter(constraints: nil, requireReviewed: true)
        #expect(AlternativeFinder.candidates(for: exercise("chest_press"), role: .main, in: PlanFixtures.unreviewed, filter: filter).isEmpty)
        #expect(!AlternativeFinder.candidates(for: exercise("chest_press"), role: .main, in: exercises, filter: filter).isEmpty)
    }

    @Test func suggestionsHereUseStoredFirstThenSearchEverything() {
        let dumbbells = equipment(.dumbbellBench)
        let options = AlternativeFinder.suggestions(
            for: exercise("chest_press"), role: .main, stored: ["push_up", "dumbbell_bench_press"],
            in: exercises, filter: demo, equipment: dumbbells
        )
        #expect(options.map(\.id) == ["push_up", "dumbbell_bench_press", "incline_push_up"])
        // Nothing stored: the whole database is searched.
        let searched = AlternativeFinder.suggestions(for: exercise("leg_press"), role: .main, stored: [], in: exercises, filter: demo, equipment: dumbbells)
        #expect(searched.map(\.id) == ["bodyweight_squat", "goblet_squat", "wall_sit"])
    }

    @Test func bodyweightTemplateLeavesNoPullAlternative() {
        let options = AlternativeFinder.suggestions(
            for: exercise("lat_pulldown"), role: .main, stored: ["band_lat_pulldown"],
            in: exercises, filter: demo, equipment: equipment(.bodyweight)
        )
        #expect(options.isEmpty)
    }

    @Test func templatesAlwaysIncludeBodyweight() {
        for template in GymTemplate.allCases {
            #expect(template.equipmentIDs(allEquipment: allEquipment).contains("bodyweight"))
        }
        #expect(equipment(.fullGym).count == 16)
    }
}

struct SessionAdjustmentTests {
    private let defaults = try! TrainingPolicy.loadBundled().swapDefaults
    private let exercises = try! SeedImporter.loadBundled().exercises.items

    private func snapshot(_ id: String, _ planned: WeeklyTemplate.Item) -> SessionItemSnapshot {
        let record = exercises.first { $0.id == id }!
        let item = planned.planned(order: 0)
        return SessionItemSnapshot(
            plannedItemID: item.id, plannedExerciseID: id, performedExerciseID: id, nameZh: record.nameZh, nameEn: record.nameEn,
            role: item.role, trackingMode: item.trackingMode, sets: item.sets, reps: item.reps, durationSeconds: item.durationSeconds,
            restSeconds: item.restSeconds, estimatedRepSeconds: item.estimatedRepSeconds, transitionSeconds: item.transitionSeconds,
            intensity: item.intensity, metValue: CalorieEstimator.met(for: record, intensity: item.intensity), skipped: false
        )
    }

    @Test func swapKeepsSetsRepsAndRestAndRecordsBoth() {
        let press = snapshot("chest_press", item("chest_press", sets: 3, reps: 10, rest: 90))
        let swapped = SessionAdjustment.swap(press, to: exercises.first { $0.id == "push_up" }!, defaults: defaults)
        #expect(swapped.plannedExerciseID == "chest_press")
        #expect(swapped.performedExerciseID == "push_up")
        #expect(swapped.isSwapped)
        #expect(swapped.nameZh == "伏地挺身")
        #expect(swapped.sets == 3)
        #expect(swapped.reps == 10)
        #expect(swapped.restSeconds == 90)
        #expect(swapped.metValue == 3.0)
    }

    @Test func cardioSwapKeepsTimeAndIntensity() {
        let rowing = snapshot("rowing", cardio("rowing", .main, minutes: 10, .moderate))
        let bike = SessionAdjustment.swap(rowing, to: exercises.first { $0.id == "stationary_bike" }!, defaults: defaults)
        #expect(bike.durationSeconds == 600)
        #expect(bike.intensity == .moderate)
        #expect(bike.metValue == 5.0)
    }

    @Test func changingTrackingModeUsesPolicyDefaults() {
        var plank = exercises.first { $0.id == "push_up" }!
        plank.trackingMode = .time
        let press = snapshot("chest_press", item("chest_press"))
        let swapped = SessionAdjustment.swap(press, to: plank, defaults: defaults)
        #expect(swapped.trackingMode == .time)
        #expect(swapped.durationSeconds == defaults.durationSeconds)
        #expect(swapped.reps == nil)
    }

    @Test func missingSkipsStartedAndSkippedItems() {
        let byID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let press = snapshot("chest_press", item("chest_press"))
        let pull = snapshot("lat_pulldown", item("lat_pulldown"))
        var row = snapshot("seated_row_machine", item("seated_row_machine"))
        row.skipped = true
        let squat = snapshot("bodyweight_squat", item("bodyweight_squat"))
        let missing = SessionAdjustment.missing([press, pull, row, squat], exercises: byID, equipment: ["bodyweight"], loggedItemIDs: [pull.plannedItemID])
        #expect(missing.map(\.plannedExerciseID) == ["chest_press"])
    }

    @Test func skippedItemKeepsTheDayFromCompleting() {
        var press = snapshot("chest_press", item("chest_press", sets: 1))
        press.skipped = true
        let squat = snapshot("bodyweight_squat", item("bodyweight_squat", sets: 1))
        let log = SetLog(sessionID: UUID(), plannedItemID: squat.plannedItemID, index: 0, actualReps: 12, status: .done, completedAt: .now)
        let totals = SessionProgress.totals([press, squat], logs: [log])
        #expect(totals.complete == 1)
        #expect(totals.planned == 2)
    }
}

@MainActor
struct LocationFlowTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let monday9am = Date(timeIntervalSince1970: 1_796_605_200)

    init() throws {
        container = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: container.mainContext)
    }

    private var service: WorkoutSessionService { WorkoutSessionService(context: context) }
    private var defaults: TrainingPolicy.SwapDefaults { try! TrainingPolicy.loadBundled().swapDefaults }

    private func monday() throws -> WorkoutDay {
        try #require(try context.fetch(FetchDescriptor<WorkoutDay>()).first { $0.localDate == "2026-12-07" })
    }

    private func records() throws -> [ExerciseRecord] {
        try context.fetch(FetchDescriptor<Exercise>()).map(\.record)
    }

    @Test func demoPlanStoresAlternativesForMainItemsOnly() throws {
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        let items = try monday().items
        #expect(items.first { $0.exerciseID == "chest_press" }?.alternativeExerciseIDs == ["dumbbell_bench_press", "incline_push_up", "push_up"])
        #expect(items.first { $0.exerciseID == "lat_pulldown" }?.alternativeExerciseIDs == ["band_lat_pulldown"])
        #expect(items.filter { $0.role != .main }.allSatisfy { $0.alternativeExerciseIDs.isEmpty })
    }

    /// SPEC §13.1 step 5: missing equipment can be swapped, tested with a location template.
    @Test func dumbbellLocationSwapsMachinesForTodayOnly() throws {
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        let day = try monday()
        let all = try records()
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        let hotel = TrainingLocation(gymID: nil, name: "飯店健身房", equipmentIDs: GymTemplate.dumbbellBench.equipmentIDs(allEquipment: []))
        let preview = day.orderedItems.map { WorkoutSessionService.snapshot($0, exercise: exercises[$0.exerciseID]) }
        let stored = Dictionary(uniqueKeysWithValues: day.items.map { ($0.id, $0.alternativeExerciseIDs) })

        let entries = MissingEquipmentCheck.entries(
            preview, stored: stored, exercises: all, filter: ExerciseFilter(constraints: nil, requireReviewed: false),
            location: hotel, loggedItemIDs: []
        )
        // Treadmill warm-up, chest press, lat pulldown, seated row, rowing, bike cool-down all need missing machines.
        #expect(entries.count == 6)
        let press = try #require(entries.first { $0.item.plannedExerciseID == "chest_press" })
        #expect(press.options.first?.id == "dumbbell_bench_press")
        let pull = try #require(entries.first { $0.item.plannedExerciseID == "lat_pulldown" })
        #expect(pull.options.isEmpty)

        var swaps: [UUID: ExerciseRecord] = [:]
        var skips: Set<UUID> = []
        for entry in entries {
            if let option = entry.options.first { swaps[entry.id] = option } else { skips.insert(entry.id) }
        }
        let session = try service.start(
            day: day, planVersion: 1, location: hotel, weightKg: nil, exercises: exercises,
            today: LocalDate("2026-12-07")!, now: monday9am, swaps: swaps, skips: skips, swapDefaults: defaults
        )
        let performed = session.itemsSnapshot.map(\.performedExerciseID)
        #expect(performed[1] == "dumbbell_bench_press")
        #expect(session.itemsSnapshot[2].skipped)
        #expect(session.gymID == nil)
        #expect(session.gymNameSnapshot == "飯店健身房")
        // The plan itself is unchanged.
        #expect(try monday().items.map(\.exerciseID).contains("chest_press"))
        // Nothing left missing after the swaps.
        #expect(MissingEquipmentCheck.entries(
            session.itemsSnapshot, stored: stored, exercises: all, filter: ExerciseFilter(constraints: nil, requireReviewed: false),
            location: hotel, loggedItemIDs: []
        ).isEmpty)
    }

    @Test func busySwapDoesNotChangeTheLocation() throws {
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        let gym = try GymStore.defaultGym(in: context, now: monday9am)
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        let session = try service.start(
            day: monday(), planVersion: 1, location: GymStore.location(gym), weightKg: nil, exercises: exercises,
            today: LocalDate("2026-12-07")!, now: monday9am
        )
        let press = session.itemsSnapshot[1]
        try service.apply(session, swaps: [press.plannedItemID: exercises["push_up"]!.record], skips: [], defaults: defaults)
        #expect(session.itemsSnapshot[1].performedExerciseID == "push_up")
        #expect(gym.availableEquipmentIDs.contains("chest_press_machine"))
    }

    @Test func notHereRemovesEquipmentFromTheLocation() throws {
        let gym = try GymStore.defaultGym(in: context, now: monday9am)
        try GymStore.removeEquipment(["chest_press_machine"], fromGym: gym.id, in: context)
        #expect(!gym.availableEquipmentIDs.contains("chest_press_machine"))
        // A one-off location has nothing saved to change.
        try GymStore.removeEquipment(["dumbbell"], fromGym: nil, in: context)
        #expect(gym.availableEquipmentIDs.contains("dumbbell"))
    }

    @Test func switchingLocationMidSessionRechecksOnlyUnstartedItems() throws {
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        let session = try service.start(
            day: monday(), planVersion: 1, location: GymStore.location(GymStore.defaultGym(in: context, now: monday9am)),
            weightKg: nil, exercises: exercises, today: LocalDate("2026-12-07")!, now: monday9am
        )
        for item in session.itemsSnapshot.prefix(2) {
            for index in 0..<item.sets {
                try service.logSet(session, item: item.plannedItemID, index: index, reps: item.reps, durationSeconds: item.durationSeconds, now: monday9am)
            }
        }
        let home = TrainingLocation(gymID: nil, name: "家裡", equipmentIDs: GymTemplate.bodyweight.equipmentIDs(allEquipment: []))
        try service.switchLocation(session, to: home)
        let logged = Set(try service.logs(session).map(\.plannedItemID))
        let entries = MissingEquipmentCheck.entries(
            session.itemsSnapshot, stored: [:], exercises: try records(), filter: ExerciseFilter(constraints: nil, requireReviewed: false),
            location: session.location, loggedItemIDs: logged
        )
        #expect(entries.map(\.item.plannedExerciseID) == ["lat_pulldown", "seated_row_machine", "rowing", "stationary_bike"])
    }

    @Test func gymDefaultsAndDeletion() throws {
        let first = try GymStore.defaultGym(in: context, now: monday9am)
        let home = try GymStore.create(from: .bodyweight, name: "家裡", in: context, now: monday9am.addingTimeInterval(1))
        #expect(first.isDefault)
        #expect(!home.isDefault)
        #expect(home.availableEquipmentIDs == ["bodyweight"])
        try GymStore.setDefault(home, in: context)
        #expect(home.isDefault && !first.isDefault)
        try GymStore.delete(home, in: context)
        #expect(first.isDefault)
    }

    @Test func removingDefaultEquipmentFlagsFutureDays() throws {
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        let gym = try GymStore.defaultGym(in: context, now: monday9am)
        #expect(try GymStore.affectedFutureDays(gym: gym, from: LocalDate("2026-12-07")!, in: context).isEmpty)
        gym.availableEquipmentIDs.removeAll { $0 == "leg_press_machine" }
        let affected = try GymStore.affectedFutureDays(gym: gym, from: LocalDate("2026-12-21")!, in: context)
        // Lower-body days (Tue, Sat) from 12/21 on: 22, 26, 29.
        #expect(affected.map(\.localDate) == ["2026-12-22", "2026-12-26", "2026-12-29"])
    }

    @Test func todayLocationResetsOnAnotherDay() throws {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        let hotel = TrainingLocation(gymID: nil, name: "飯店", equipmentIDs: ["dumbbell"])
        TodayLocationStore.save(hotel, for: LocalDate("2026-12-07")!, defaults: defaults)
        #expect(TodayLocationStore.load(for: LocalDate("2026-12-07")!, defaults: defaults) == hotel)
        #expect(TodayLocationStore.load(for: LocalDate("2026-12-08")!, defaults: defaults) == nil)
    }
}
