import Foundation
import SwiftData
import Testing
@testable import Kitaeka

@MainActor
struct BackupTests {
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let monday9am = Date(timeIntervalSince1970: 1_796_605_200)
    private let exportTime = Date(timeIntervalSince1970: 1_796_700_000)

    /// A store with a demo plan, a swapped and partly logged session, a finished session and an edited location.
    private func populated() throws -> ModelContainer {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        try SeedImporter.importIfNeeded(into: context)
        try DemoPlan.activate(in: context, now: monday9am, timeZone: taipei)
        let gym = try GymStore.defaultGym(in: context, now: monday9am)
        gym.name = "公司附近健身房"
        try GymStore.create(from: .bodyweight, name: "家裡", in: context, now: monday9am)
        context.insert(UserProfile(weightKg: 70, goals: [.habit], experience: .beginner, preferredWeekdays: [1, 2, 4, 6], defaultMinutes: 30, updatedAt: monday9am))

        let service = WorkoutSessionService(context: context)
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        let days = try context.fetch(FetchDescriptor<WorkoutDay>())
        let monday = try #require(days.first { $0.localDate == "2026-12-07" })
        let session = try service.start(
            day: monday, planVersion: 1, location: GymStore.location(gym), weightKg: 70, exercises: exercises,
            today: LocalDate("2026-12-07")!, now: monday9am
        )
        try service.apply(session, swaps: [session.itemsSnapshot[1].plannedItemID: exercises["push_up"]!.record], skips: [session.itemsSnapshot[2].plannedItemID], defaults: TrainingPolicy.loadBundled().swapDefaults)
        for item in session.itemsSnapshot where !item.skipped {
            for index in 0..<item.sets {
                try service.logSet(session, item: item.plannedItemID, index: index, reps: item.reps, weightKg: item.reps == nil ? nil : 12.5, durationSeconds: item.durationSeconds, now: monday9am.addingTimeInterval(600))
            }
        }
        try service.finish(session, endedAt: monday9am.addingTimeInterval(1800)) { _ in false }
        return container
    }

    private func counts(_ context: ModelContext) throws -> [Int] {
        [
            try context.fetchCount(FetchDescriptor<Equipment>()), try context.fetchCount(FetchDescriptor<Exercise>()),
            try context.fetchCount(FetchDescriptor<GymProfile>()), try context.fetchCount(FetchDescriptor<UserProfile>()),
            try context.fetchCount(FetchDescriptor<WorkoutPlan>()), try context.fetchCount(FetchDescriptor<WorkoutDay>()),
            try context.fetchCount(FetchDescriptor<WorkoutSession>()), try context.fetchCount(FetchDescriptor<SetLog>()),
        ]
    }

    private func export(_ context: ModelContext) throws -> Data {
        try Backup.encode(Backup.make(from: context, now: exportTime, appearance: .dark))
    }

    @Test func roundTripIsIdentical() throws {
        let source = try populated()
        let data = try export(source.mainContext)

        let target = try Persistence.makeContainer(inMemory: true)
        try Backup.replaceAll(with: Backup.read(data), in: target.mainContext, now: exportTime, currentAppearance: .system)
        #expect(try export(target.mainContext) == data)
        #expect(try counts(target.mainContext) == counts(source.mainContext))

        let session = try #require(try target.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(session.status == .partial)
        #expect(session.itemsSnapshot[1].performedExerciseID == "push_up")
        #expect(session.itemsSnapshot[2].skipped)
        #expect(session.estimatedKcal != nil)
    }

    /// SPEC §9.1 驗收: export → clear → import gives the same plans, history and statistics.
    @Test func exportClearImportKeepsStatistics() throws {
        let container = try populated()
        let context = container.mainContext
        let before = try summary(context)
        let data = try export(context)

        try Backup.deleteAll(in: context)
        try context.save()
        #expect(try counts(context).allSatisfy { $0 == 0 })

        try Backup.replaceAll(with: Backup.read(data), in: context, now: exportTime, currentAppearance: .system)
        #expect(try summary(context) == before)
        #expect(before.completedDays + before.partialDays == 1)
        #expect(before.minutes == 30)
    }

    @Test func importingTwiceDoesNotDuplicate() throws {
        let container = try populated()
        let context = container.mainContext
        let expected = try counts(context)
        let file = try Backup.read(export(context))
        try Backup.replaceAll(with: file, in: context, now: exportTime, currentAppearance: .system)
        try Backup.replaceAll(with: file, in: context, now: exportTime, currentAppearance: .system)
        #expect(try counts(context) == expected)
        #expect(try export(context) == Backup.encode(file))
    }

    @Test func newerFormatIsRejectedAndDataUnchanged() throws {
        let container = try populated()
        var file = try Backup.make(from: container.mainContext, now: exportTime, appearance: .system)
        file.formatVersion = BackupFile.currentFormatVersion + 1
        #expect(throws: BackupError.newerFormat(BackupFile.currentFormatVersion + 1)) {
            try Backup.read(Backup.encode(file))
        }
    }

    @Test func damagedFilesAreRejected() throws {
        let container = try populated()
        let context = container.mainContext
        let before = try export(context)

        #expect(throws: BackupError.self) { try Backup.read(Data("not json".utf8)) }
        var json = try #require(try JSONSerialization.jsonObject(with: before) as? [String: Any])
        json.removeValue(forKey: "sessions")
        #expect(throws: BackupError.self) { try Backup.read(JSONSerialization.data(withJSONObject: json)) }

        var file = try Backup.read(before)
        file.setLogs[0].sessionID = UUID()
        #expect(throws: BackupError.self) { try Backup.validate(file) }
        file = try Backup.read(before)
        file.days.append(file.days[0])
        #expect(throws: BackupError.duplicateID("課表日 \(file.days[0].id.uuidString)")) { try Backup.validate(file) }
        file = try Backup.read(before)
        file.days[0].items.append(PlanFixtures.week.days[0].items[1].planned(order: 9))
        file.days[0].items[file.days[0].items.count - 1].exerciseID = "missing_move"
        #expect(throws: BackupError.brokenReference("\(file.days[0].localDate) 的動作 missing_move")) { try Backup.validate(file) }

        #expect(try export(context) == before)
    }

    @Test func containsNoKeyAndKeepsSettings() throws {
        let container = try populated()
        let data = try export(container.mainContext)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.localizedCaseInsensitiveContains("apikey"))
        #expect(!text.contains("sk-"))
        #expect(try Backup.read(data).settings.appearance == .dark)
        #expect(try Backup.read(data).formatVersion == 1)
    }

    @Test func importKeepsASafetyCopyOfCurrentData() throws {
        let current = try populated()
        let currentData = try export(current.mainContext)
        let empty = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: empty.mainContext)
        try Backup.replaceAll(with: Backup.read(Backup.encode(Backup.make(from: empty.mainContext, now: exportTime, appearance: .system))), in: current.mainContext, now: exportTime, currentAppearance: .dark)
        let safety = try Backup.read(Data(contentsOf: Backup.safetyCopyURL))
        #expect(try Backup.encode(safety) == currentData)
    }

    @Test func summaryAndFileName() throws {
        let container = try populated()
        let file = try Backup.read(export(container.mainContext))
        let summary = Backup.summary(file)
        #expect(summary.firstDate == "2026-12-07")
        #expect(summary.lastDate == "2026-12-31")
        #expect(summary.plans == 1)
        #expect(summary.sessions == 1)
        #expect(Backup.fileName(at: monday9am, timeZone: taipei) == "Kitaeka-backup-20261207-0900.json")
    }

    private func summary(_ context: ModelContext) throws -> MonthSummary {
        let today = LocalDate("2026-12-10")!
        let days = try context.fetch(FetchDescriptor<WorkoutDay>())
        let plans = try context.fetch(FetchDescriptor<WorkoutPlan>())
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let logs = try context.fetch(FetchDescriptor<SetLog>())
        let effective = PlanCalendar.effectiveDays(days, plans: plans, trainedDayIDs: Set(sessions.compactMap(\.workoutDayID)))
        let dayStates = effective.values.map { day in
            let session = sessions.first { $0.workoutDayID == day.id }
            return MonthSummary.Day(
                date: LocalDate(day.localDate)!,
                status: PlanCalendar.status(of: day, session: session, logs: logs.filter { $0.sessionID == session?.id }, today: today)
            )
        }
        return MonthSummary.make(
            month: today, today: today, days: dayStates,
            sessions: sessions.map { .init(date: LocalDate($0.localDate)!, status: $0.status, activeSeconds: $0.activeSeconds, estimatedKcal: $0.estimatedKcal) }
        )
    }
}

struct MonthSummaryTests {
    private func day(_ date: String, _ status: DayStatus) -> MonthSummary.Day {
        .init(date: LocalDate(date)!, status: status)
    }

    private func session(_ date: String, _ status: SessionStatus, minutes: Int, kcal: Double?) -> MonthSummary.Session {
        .init(date: LocalDate(date)!, status: status, activeSeconds: minutes * 60, estimatedKcal: kcal)
    }

    /// December 2026 starts on a Tuesday: weeks begin 12/1, 12/7, 12/14, 12/21, 12/28.
    @Test func weeksStartMondayAndAreClippedToTheMonth() {
        let summary = MonthSummary.make(month: LocalDate("2026-12-15")!, today: LocalDate("2026-12-31")!, days: [], sessions: [
            session("2026-11-30", .completed, minutes: 99, kcal: nil),
            session("2026-12-01", .completed, minutes: 30, kcal: nil),
            session("2026-12-06", .partial, minutes: 20, kcal: nil),
            session("2026-12-07", .completed, minutes: 40, kcal: nil),
            session("2026-12-31", .completed, minutes: 25, kcal: nil),
        ])
        #expect(summary.weeks.map(\.start.string) == ["2026-12-01", "2026-12-07", "2026-12-14", "2026-12-21", "2026-12-28"])
        #expect(summary.weeks.map(\.minutes) == [50, 40, 0, 0, 25])
        #expect(summary.minutes == 115)
    }

    @Test func sixWeekMonth() {
        // August 2027 starts on a Sunday and ends on a Tuesday.
        let summary = MonthSummary.make(month: LocalDate("2027-08-01")!, today: LocalDate("2027-08-01")!, days: [], sessions: [])
        #expect(summary.weeks.count == 6)
        #expect(summary.weeks.first?.start.string == "2027-08-01")
        #expect(summary.weeks.last?.start.string == "2027-08-30")
    }

    @Test func countsOnlyRealRecords() {
        let summary = MonthSummary.make(
            month: LocalDate("2026-12-01")!, today: LocalDate("2026-12-10")!,
            days: [day("2026-12-07", .completed), day("2026-12-08", .partial), day("2026-12-09", .missed), day("2026-12-10", .scheduled)],
            sessions: [
                session("2026-12-07", .completed, minutes: 30, kcal: 120),
                session("2026-12-08", .partial, minutes: 15, kcal: nil),
                session("2026-12-09", .abandoned, minutes: 3, kcal: nil),
                session("2026-12-10", .inProgress, minutes: 0, kcal: nil),
            ]
        )
        #expect(summary.completedDays == 1)
        #expect(summary.partialDays == 1)
        #expect(summary.minutes == 45)
        #expect(summary.kcal == CalorieEstimator.MonthTotal(kcal: 120, estimatedSessions: 1, excludedSessions: 1))
        #expect(summary.completion == CompletionRate(completed: 1, due: 3, partial: 1))
    }

    @Test func emptyMonthHasNoRate() {
        let summary = MonthSummary.make(month: LocalDate("2027-01-01")!, today: LocalDate("2026-12-10")!, days: [], sessions: [])
        #expect(summary.minutes == 0)
        #expect(summary.completion.rate == nil)
        #expect(summary.kcal.estimatedSessions == 0)
    }
}
