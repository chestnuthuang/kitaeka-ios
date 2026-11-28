import Foundation
import SwiftData
import Testing
@testable import Kitaeka

/// The 30-minute reference day (1728 s) as session items: warm-up walk, three strength items 2 × 12, rowing 10 min,
/// bike cool-down 4 min.
private func referenceItems() -> [SessionItemSnapshot] {
    let seed = Dictionary(uniqueKeysWithValues: try! SeedImporter.loadBundled().exercises.items.map { ($0.id, $0) })
    return PlanFixtures.upperDay.items.enumerated().map { order, item in
        let planned = item.planned(order: order)
        let record = seed[item.exerciseID]!
        return SessionItemSnapshot(
            plannedItemID: planned.id, plannedExerciseID: item.exerciseID, performedExerciseID: item.exerciseID,
            nameZh: record.nameZh, nameEn: record.nameEn, role: item.role, trackingMode: item.trackingMode, sets: item.sets,
            reps: item.reps, durationSeconds: item.durationSeconds, restSeconds: item.restSeconds,
            estimatedRepSeconds: item.estimatedRepSeconds, transitionSeconds: item.transitionSeconds, intensity: item.intensity,
            metValue: CalorieEstimator.met(for: record, intensity: item.intensity), skipped: false
        )
    }
}

struct PlanShortenerTests {
    private let items = referenceItems()
    private let level = try! TrainingPolicy.loadBundled().level(for: .beginner)

    private func shorten(_ minutes: Int, _ mode: CardioMode = .required, done: [UUID: Int] = [:], dropCardio: Bool = false, items: [SessionItemSnapshot]? = nil) -> PlanShortener.Outcome {
        PlanShortener.shorten(items ?? self.items, completeSets: done, context: .init(
            minutesLeft: minutes, cardioMode: mode, level: level, minCooldownMinutes: 3, allowDroppingRequiredCardio: dropCardio,
            isPerSide: { _ in false }, isCardio: { ["treadmill_walk", "rowing", "stationary_bike"].contains($0) }
        ))
    }

    private func result(_ outcome: PlanShortener.Outcome) throws -> (items: [SessionItemSnapshot], changes: [PlanShortener.Change], seconds: Int) {
        guard case .shortened(let items, let changes, let seconds) = outcome else {
            Issue.record("expected shortened, got \(outcome)")
            throw CancellationError()
        }
        return (items, changes, seconds)
    }

    @Test func enoughTimeChangesNothing() {
        #expect(shorten(30) == .fits)
    }

    /// SPEC §8.8 in order: cool-down to its minimum, strength from the last item to one set, then removal from the
    /// last item, keeping at least one main item. Required cardio stays at its 10-minute minimum.
    @Test func twentyMinutesFollowsTheOrder() throws {
        let (shortened, changes, seconds) = try result(shorten(20))
        #expect(seconds == 1188)
        #expect(changes == [
            .shorter(name: "固定式腳踏車", fromSeconds: 240, toSeconds: 180),
            .fewerSets(name: "胸推", from: 2, to: 1),
            .removed(name: "坐姿划船"),
            .removed(name: "滑輪下拉"),
        ])
        #expect(shortened[4].durationSeconds == 600)
        #expect(!shortened[4].isRemoved)
        #expect(shortened[0].durationSeconds == 300)
    }

    @Test func optionalCardioGoesFirst() throws {
        let (shortened, changes, _) = try result(shorten(25, .optional))
        #expect(changes.first == .removed(name: "划船機"))
        #expect(shortened[4].isRemoved)
        #expect(!shortened[1].isRemoved)
    }

    @Test func longCardioShortensToTheMinimumBeforeStrength() throws {
        var long = items
        long[4].durationSeconds = 20 * 60
        let (_, changes, _) = try result(shorten(30, items: long))
        #expect(changes.contains(.shorter(name: "划船機", fromSeconds: 1200, toSeconds: 600)))
        #expect(!changes.contains { if case .fewerSets = $0 { true } else { false } })
    }

    @Test func doneSetsAreKept() throws {
        let done = [items[0].plannedItemID: 1, items[1].plannedItemID: 2, items[2].plannedItemID: 2]
        let (shortened, changes, _) = try result(shorten(15, done: done))
        #expect(shortened[1].sets == 2)
        #expect(!shortened[1].isRemoved)
        #expect(!shortened[2].isRemoved)
        #expect(!changes.contains(.removed(name: "胸推")))
    }

    @Test func tooLittleTimeSuggestsRest() {
        guard case .suggestRest = shorten(10) else {
            Issue.record("expected rest")
            return
        }
    }

    /// Required cardio leaves only with consent (SPEC §7.2).
    @Test func requiredCardioNeedsConsent() throws {
        guard case .suggestRest = shorten(16) else {
            Issue.record("expected rest without consent")
            return
        }
        let (shortened, _, _) = try result(shorten(16, dropCardio: true))
        #expect(shortened[4].isRemoved)
        #expect(shortened.filter { $0.role == .main && !$0.isRemoved }.count == 1)
    }
}

@MainActor
struct ShortenApplyTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let monday9am = Date(timeIntervalSince1970: 1_796_605_200)

    init() throws {
        container = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: container.mainContext)
        try DemoPlan.activate(in: container.mainContext, now: monday9am, timeZone: TimeZone(identifier: "Asia/Taipei")!)
    }

    private func day(_ date: String) throws -> WorkoutDay {
        try #require(try context.fetch(FetchDescriptor<WorkoutDay>()).first { $0.localDate == date })
    }

    private func snapshots(_ day: WorkoutDay) throws -> [SessionItemSnapshot] {
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        return day.orderedItems.map { WorkoutSessionService.snapshot($0, exercise: exercises[$0.exerciseID]) }
    }

    @Test func beforeStartingOnlyTodaysDayChanges() throws {
        let monday = try day("2026-12-07")
        var items = try snapshots(monday)
        items[1].sets = 1
        items[3].removed = true
        try WorkoutSessionService(context: context).applyShortened(monday, items: items)
        #expect(monday.orderedItems.count == 5)
        #expect(monday.orderedItems[1].sets == 1)
        #expect(!monday.orderedItems.map(\.exerciseID).contains("seated_row_machine"))
        #expect(try day("2026-12-10").orderedItems.map(\.exerciseID).contains("seated_row_machine"))
    }

    /// Removed items leave today's target, so finishing the rest is a completed day.
    @Test func afterStartingFinishingTheRestCompletes() throws {
        let service = WorkoutSessionService(context: context)
        let monday = try day("2026-12-07")
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        let session = try service.start(
            day: monday, planVersion: 1, location: GymStore.location(GymStore.defaultGym(in: context, now: monday9am)),
            weightKg: nil, exercises: exercises, today: LocalDate("2026-12-07")!, now: monday9am
        )
        var items = session.itemsSnapshot
        items[3].removed = true
        try service.applyShortened(session, items: items)
        for item in session.itemsSnapshot where !item.isRemoved {
            for index in 0..<item.sets {
                try service.logSet(session, item: item.plannedItemID, index: index, reps: item.reps, durationSeconds: item.durationSeconds, now: monday9am)
            }
        }
        try service.finish(session, endedAt: monday9am.addingTimeInterval(1500)) { _ in false }
        #expect(session.status == .completed)
        try service.setFeedback(session, .hard)
        #expect(session.feedback == .hard)
    }
}

struct FeedbackSummaryTests {
    @Test func tallyOfRecentFeedback() {
        #expect(FeedbackSummary.text([]) == "（尚無回饋紀錄）")
        #expect(FeedbackSummary.text([nil, nil]) == "（尚無回饋紀錄）")
        let text = FeedbackSummary.text([.hard, nil, .appropriate, .appropriate] + Array(repeating: .easy, count: 10))
        #expect(text == "最近 8 次訓練的回饋：太輕鬆 5、剛剛好 2、太吃力 1")
    }
}

@MainActor
struct FeedbackToPlannerTests {
    @Test func recentFeedbackReachesThePlanner() async throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        try SeedImporter.importIfNeeded(into: context)
        let now = Date(timeIntervalSince1970: 1_796_605_200)
        _ = try GymStore.defaultGym(in: context, now: now)
        let session = WorkoutSession(workoutDayID: nil, localDate: "2026-12-01", planVersion: 1, startedAt: now, gymID: nil, gymNameSnapshot: "x", equipmentIDs: [], weightKgSnapshot: nil, itemsSnapshot: [])
        session.endedAt = now
        session.feedback = .appropriate
        context.insert(session)
        try context.save()

        let client = MockAIPlannerClient(parsed: parsedFixture(), templates: [PlanFixtures.week])
        let model = PlanGenerationModel(context: context, makeClient: { client }, now: { now })
        model.rawText = "x"
        model.parse()
        await model.task?.value
        model.generate()
        await model.task?.value
        #expect(client.calls.templateRequests.first?.recentFeedback == "最近 1 次訓練的回饋：太輕鬆 0、剛剛好 1、太吃力 0")
    }
}
