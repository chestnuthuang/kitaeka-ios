import Foundation
import SwiftData
import Testing
@testable import Kitaeka

struct CountdownTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let item = UUID()

    @Test func runsFromPersistedEndTime() {
        let timer = Countdown.start(.rest, item: item, setIndex: 0, seconds: 60, now: start)
        #expect(Countdown.remaining(timer, now: start) == 60)
        #expect(Countdown.remaining(timer, now: start.addingTimeInterval(20.2)) == 40)
        // Relaunched long after: already over, never negative.
        #expect(Countdown.remaining(timer, now: start.addingTimeInterval(600)) == 0)
    }

    @Test func pauseKeepsSecondsLeftUntilResumed() {
        let timer = Countdown.start(.exercise, item: item, setIndex: 0, seconds: 600, now: start)
        let paused = Countdown.pause(timer, now: start.addingTimeInterval(100))
        #expect(Countdown.isPaused(paused))
        #expect(Countdown.remaining(paused, now: start.addingTimeInterval(5000)) == 500)
        let resumed = Countdown.resume(paused, now: start.addingTimeInterval(5000))
        #expect(Countdown.remaining(resumed, now: start.addingTimeInterval(5100)) == 400)
    }

    @Test func extendAddsFifteenSeconds() {
        let timer = Countdown.start(.rest, item: item, setIndex: 0, seconds: 60, now: start)
        let extended = Countdown.extend(timer, by: 15, now: start.addingTimeInterval(50))
        #expect(Countdown.remaining(extended, now: start.addingTimeInterval(50)) == 25)
        let paused = Countdown.extend(Countdown.pause(timer, now: start.addingTimeInterval(10)), by: 15, now: start)
        #expect(Countdown.remaining(paused, now: start) == 65)
    }

    @Test func survivesEncoding() throws {
        let timer = Countdown.pause(Countdown.start(.rest, item: item, setIndex: 1, seconds: 90, now: start), now: start.addingTimeInterval(30))
        let decoded = try JSONDecoder().decode(TimerState.self, from: JSONEncoder().encode(timer))
        #expect(decoded == timer)
        #expect(Countdown.remaining(decoded, now: .distantFuture) == 60)
    }
}

struct CalendarPlannerTests {
    private let template = try! DemoPlan.loadTemplate()
    private let constraints = DemoPlan.constraints(monthKey: "2026-12")

    @Test func demoTemplateIsValid() throws {
        #expect(PlanValidator.validate(template, context: try PlanFixtures.context(constraints: constraints)) == [])
    }

    @Test func effectiveFromSkipsTodayOnceTrained() {
        let today = LocalDate("2026-11-28")!
        #expect(CalendarPlanner.effectiveFrom(today: today, todayHasSession: false) == today)
        #expect(CalendarPlanner.effectiveFrom(today: today, todayHasSession: true).string == "2026-11-29")
    }

    @Test func expandsFromStartToMonthEndByWeekday() {
        let days = CalendarPlanner.expand(template, planID: UUID(), from: LocalDate("2026-12-07")!, timeZoneID: "Asia/Taipei", constraints: constraints)
        #expect(days.count == 25)
        #expect(days.first?.localDate == "2026-12-07")
        #expect(days.last?.localDate == "2026-12-31")
        // 12/7 Monday upper, 12/9 Wednesday rest, 12/13 Sunday rest.
        #expect(days[0].title == "上半身訓練")
        #expect(days[0].timeBudgetSeconds == 1800)
        #expect(days[2].dayType == .rest)
        #expect(days[2].items.isEmpty)
        #expect(days[6].dayType == .rest)
        #expect(days[5].timeBudgetSeconds == 3600)
        #expect(days.allSatisfy { $0.timeZoneID == "Asia/Taipei" })
        // Fresh item IDs per day, so set logs of one day never match another.
        #expect(Set(days.flatMap { $0.items.map(\.id) }).count == days.reduce(0) { $0 + $1.items.count })
    }

    @Test func doesNotCreatePastDatesOrCrossIntoNextMonth() {
        let days = CalendarPlanner.expand(template, planID: UUID(), from: LocalDate("2026-11-28")!, timeZoneID: "UTC", constraints: constraints)
        #expect(days.map(\.localDate) == ["2026-11-28", "2026-11-29", "2026-11-30"])
    }

    @Test func leapFebruary() {
        let days = CalendarPlanner.expand(template, planID: UUID(), from: LocalDate("2028-02-01")!, timeZoneID: "UTC", constraints: constraints)
        #expect(days.count == 29)
    }
}

@MainActor
struct WorkoutFlowTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    /// 2026-12-07 09:00 in Taipei, a Monday (upper-body day).
    private let monday9am = Date(timeIntervalSince1970: 1_796_605_200)

    init() throws {
        container = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: container.mainContext)
    }

    private var service: WorkoutSessionService { WorkoutSessionService(context: context) }

    private func exercises() throws -> [String: Exercise] {
        Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
    }

    private func day(_ date: String) throws -> WorkoutDay {
        try #require(try context.fetch(FetchDescriptor<WorkoutDay>()).first { $0.localDate == date })
    }

    private func startMonday(weightKg: Double? = nil) throws -> WorkoutSession {
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        return try service.start(
            day: day("2026-12-07"), planVersion: 1, location: GymStore.location(GymStore.defaultGym(in: context, now: monday9am)),
            weightKg: weightKg, exercises: exercises(), today: LocalDate("2026-12-07")!, now: monday9am
        )
    }

    private func logAll(_ session: WorkoutSession, at time: Date) throws {
        for item in session.itemsSnapshot {
            for index in 0..<item.sets {
                try service.logSet(session, item: item.plannedItemID, index: index, reps: item.reps, durationSeconds: item.durationSeconds, now: time)
            }
        }
    }

    private func perSide(_ id: String) -> Bool { id == "dumbbell_row" }

    @Test func demoPlanActivatesWithDefaultGym() throws {
        let plan = try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        #expect(plan.isDemo)
        #expect(plan.status == .active)
        #expect(plan.effectiveFrom == "2026-12-07")
        #expect(try context.fetchCount(FetchDescriptor<WorkoutDay>()) == 25)
        let gym = try #require(try context.fetch(FetchDescriptor<GymProfile>()).first)
        #expect(gym.isDefault)
        #expect(gym.availableEquipmentIDs.count == 16)
    }

    @Test func newVersionKeepsTrainedDaysAndArchivesOld() throws {
        let session = try startMonday()
        let first = try #require(try context.fetch(FetchDescriptor<WorkoutPlan>()).first)

        let second = try DemoPlan.activate(in: context, now: monday9am.addingTimeInterval(3600), timeZone: taipei)
        #expect(first.status == .archived)
        #expect(second.version == 2)
        #expect(second.effectiveFrom == "2026-12-08")
        let days = try context.fetch(FetchDescriptor<WorkoutDay>())
        // The trained Monday stays with its session; every other date belongs to version 2 once.
        #expect(days.count == 25)
        #expect(days.first { $0.localDate == "2026-12-07" }?.id == session.workoutDayID)
        #expect(days.filter { $0.localDate != "2026-12-07" }.allSatisfy { $0.planID == second.id })
    }

    @Test func snapshotCopiesNamesAndMET() throws {
        let session = try startMonday()
        #expect(session.status == .inProgress)
        #expect(session.gymNameSnapshot == "完整健身房")
        #expect(session.itemsSnapshot.map(\.nameZh) == ["跑步機快走", "胸推", "滑輪下拉", "坐姿划船", "划船機", "固定式腳踏車"])
        #expect(session.itemsSnapshot[0].metValue == 3.0)
        #expect(session.itemsSnapshot[4].metValue == 5.0)
    }

    @Test func doubleTapLogsOneSetAndUndoRemovesIt() throws {
        let session = try startMonday()
        let press = session.itemsSnapshot[1]
        try service.logSet(session, item: press.plannedItemID, index: 0, reps: 12, weightKg: 20, now: monday9am)
        try service.logSet(session, item: press.plannedItemID, index: 0, reps: 12, weightKg: 20, now: monday9am)
        #expect(try service.logs(session).count == 1)
        try service.undoSet(session, item: press.plannedItemID, index: 0)
        #expect(try service.logs(session).isEmpty)
    }

    @Test func finishAllSetsIsCompleted() throws {
        let session = try startMonday(weightKg: 70)
        try logAll(session, at: monday9am.addingTimeInterval(1500))
        try service.finish(session, endedAt: monday9am.addingTimeInterval(1800), isPerSide: perSide)
        #expect(session.status == .completed)
        #expect(session.elapsedSeconds == 1800)
        #expect(session.activeSeconds == 1800)
        #expect(session.timerState == nil)
        #expect(try #require(session.estimatedKcal) > 0)
    }

    @Test func noWeightMeansNoKcal() throws {
        let session = try startMonday(weightKg: nil)
        try logAll(session, at: monday9am)
        try service.finish(session, endedAt: monday9am.addingTimeInterval(1800), isPerSide: perSide)
        #expect(session.estimatedKcal == nil)
    }

    @Test func cardioEndedEarlyIsPartial() throws {
        let session = try startMonday()
        try logAll(session, at: monday9am)
        let rowing = session.itemsSnapshot[4]
        try service.logSet(session, item: rowing.plannedItemID, index: 0, durationSeconds: 300, now: monday9am)
        try service.finish(session, endedAt: monday9am.addingTimeInterval(1800), isPerSide: perSide)
        #expect(session.status == .partial)
    }

    @Test func endingWithNothingLoggedIsAbandoned() throws {
        let session = try startMonday()
        try service.finish(session, endedAt: monday9am.addingTimeInterval(60), isPerSide: perSide)
        #expect(session.status == .abandoned)
    }

    @Test func partialSessionContinuesSameDayWithoutCountingTheGap() throws {
        let session = try startMonday()
        try service.logSet(session, item: session.itemsSnapshot[1].plannedItemID, index: 0, reps: 12, now: monday9am.addingTimeInterval(600))
        try service.finish(session, endedAt: monday9am.addingTimeInterval(900), isPerSide: perSide)
        #expect(session.status == .partial)

        let evening = monday9am.addingTimeInterval(9 * 3600)
        let resumed = try service.start(
            day: day("2026-12-07"), planVersion: 1, location: GymStore.location(GymStore.defaultGym(in: context, now: evening)),
            weightKg: nil, exercises: exercises(), today: LocalDate("2026-12-07")!, now: evening
        )
        #expect(resumed.id == session.id)
        #expect(resumed.status == .inProgress)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSession>()) == 1)
        try service.finish(resumed, endedAt: evening.addingTimeInterval(600), isPerSide: perSide)
        #expect(resumed.elapsedSeconds == 1500)
    }

    @Test func partialFromAnEarlierDayIsNotReopened() throws {
        let session = try startMonday()
        try service.logSet(session, item: session.itemsSnapshot[1].plannedItemID, index: 0, reps: 12, now: monday9am)
        try service.finish(session, endedAt: monday9am.addingTimeInterval(600), isPerSide: perSide)
        let tuesday = monday9am.addingTimeInterval(86400)
        let again = try service.start(
            day: day("2026-12-07"), planVersion: 1, location: GymStore.location(GymStore.defaultGym(in: context, now: tuesday)),
            weightKg: nil, exercises: exercises(), today: LocalDate("2026-12-08")!, now: tuesday
        )
        #expect(again.status == .partial)
    }

    @Test func staleSessionClosesNextDayAtLastActivity() throws {
        let session = try startMonday()
        let lastSet = monday9am.addingTimeInterval(1200)
        try service.logSet(session, item: session.itemsSnapshot[1].plannedItemID, index: 0, reps: 12, now: lastSet)
        try service.setTimer(session, Countdown.start(.rest, item: session.itemsSnapshot[1].plannedItemID, setIndex: 0, seconds: 60, now: lastSet))

        try service.closeStaleSessions(today: LocalDate("2026-12-07")!, isPerSide: perSide)
        #expect(session.status == .inProgress)

        try service.closeStaleSessions(today: LocalDate("2026-12-08")!, isPerSide: perSide)
        #expect(session.status == .partial)
        #expect(session.endedAt == lastSet)
        #expect(session.elapsedSeconds == 1200)
        #expect(session.timerState == nil)
    }

    @Test func staleSessionWithoutSetsIsAbandoned() throws {
        let session = try startMonday()
        try service.closeStaleSessions(today: LocalDate("2026-12-08")!, isPerSide: perSide)
        #expect(session.status == .abandoned)
    }

    @Test func timerAndSetsSurviveReopeningTheStore() throws {
        let url = URL.temporaryDirectory.appending(path: "flow-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let sessionID: UUID
        let timer: TimerState
        do {
            let container = try Persistence.makeContainer(url: url)
            let context = container.mainContext
            try SeedImporter.importIfNeeded(into: context)
            try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
            let service = WorkoutSessionService(context: context)
            let day = try #require(try context.fetch(FetchDescriptor<WorkoutDay>()).first { $0.localDate == "2026-12-07" })
            let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
            let session = try service.start(
                day: day, planVersion: 1, location: GymStore.location(GymStore.defaultGym(in: context, now: monday9am)), weightKg: nil,
                exercises: exercises, today: LocalDate("2026-12-07")!, now: monday9am
            )
            let press = session.itemsSnapshot[1].plannedItemID
            try service.logSet(session, item: press, index: 0, reps: 10, weightKg: 22.5, now: monday9am)
            timer = Countdown.pause(Countdown.start(.rest, item: press, setIndex: 0, seconds: 60, now: monday9am), now: monday9am.addingTimeInterval(15))
            try service.setTimer(session, timer)
            sessionID = session.id
        }

        let reopened = try Persistence.makeContainer(url: url)
        let session = try #require(try reopened.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(session.id == sessionID)
        #expect(session.status == .inProgress)
        #expect(session.timerState == timer)
        #expect(Countdown.remaining(try #require(session.timerState), now: .now) == 45)
        let logs = try WorkoutSessionService(context: reopened.mainContext).logs(session)
        #expect(logs.map(\.actualWeightKg) == [22.5])
    }
}
