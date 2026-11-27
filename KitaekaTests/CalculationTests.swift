import Foundation
import Testing
@testable import Kitaeka

func item(
    _ exerciseID: String,
    _ role: ExerciseRole = .main,
    sets: Int = 2,
    reps: Int? = 12,
    duration: Int? = nil,
    rest: Int = 60,
    repSeconds: Int? = 4,
    intensity: Intensity? = nil,
    transition: Int = 30
) -> WeeklyTemplate.Item {
    let mode: TrackingMode = duration == nil ? .reps : .time
    return WeeklyTemplate.Item(
        exerciseID: exerciseID, role: role, trackingMode: mode, sets: sets,
        reps: mode == .reps ? reps : nil, durationSeconds: duration, restSeconds: rest,
        estimatedRepSeconds: mode == .reps ? repSeconds : nil, suggestedWeightKg: nil, intensity: intensity,
        transitionSeconds: transition
    )
}

func cardio(_ id: String, _ role: ExerciseRole, minutes: Int, _ intensity: Intensity, transition: Int = 0) -> WeeklyTemplate.Item {
    item(id, role, sets: 1, duration: minutes * 60, rest: 0, intensity: intensity, transition: transition)
}

struct WorkoutTimeEstimatorTests {
    @Test func specExample294Seconds() {
        let planned = item("chest_press", sets: 3, reps: 12, rest: 60, repSeconds: 4, transition: 30).planned(order: 0)
        #expect(WorkoutTimeEstimator.seconds(for: planned, isPerSide: false) == 294)
    }

    @Test func perSideDoublesWorkButNotRest() {
        let planned = item("dumbbell_row", sets: 2, reps: 10, rest: 60, repSeconds: 4, transition: 30).planned(order: 0)
        // 2 × 10 × 4 × 2 + 1 × 60 + 30
        #expect(WorkoutTimeEstimator.seconds(for: planned, isPerSide: true) == 250)
    }

    @Test func timedItemAndSingleSetHaveNoRest() {
        let planned = cardio("rowing", .main, minutes: 10, .moderate, transition: 30).planned(order: 0)
        #expect(WorkoutTimeEstimator.seconds(for: planned, isPerSide: false) == 630)
    }

    @Test func missingNumbersCannotBeEstimated() {
        var planned = item("chest_press").planned(order: 0)
        planned.estimatedRepSeconds = nil
        #expect(WorkoutTimeEstimator.seconds(for: planned, isPerSide: false) == nil)
    }

    /// SPEC §7.2 30-minute reference: 5 + 9.3 + 10 (+30 s) + 4 ≈ 28.8 minutes.
    @Test func thirtyMinuteReferenceDay() {
        let items = PlanFixtures.upperDay.items.enumerated().map { $1.planned(order: $0) }
        #expect(WorkoutTimeEstimator.seconds(for: items, isPerSide: { _ in false }) == 1728)
    }
}

struct CalorieEstimatorTests {
    @Test func specExample129kcal() {
        let kcal = CalorieEstimator.kcal(met: 3.5, weightKg: 70, minutes: 30)
        #expect(kcal.rounded() == 129)
    }

    @Test func sessionSplitsActiveTimeByCompletedShare() throws {
        let items = [
            CalorieEstimator.Item(met: 3.5, plannedSeconds: 600, completedFraction: 1),
            CalorieEstimator.Item(met: 5.0, plannedSeconds: 600, completedFraction: 0.5),
        ]
        let kcal = try #require(CalorieEstimator.session(weightKg: 70, activeSeconds: 900, items: items))
        // 600 s at 3.5 MET and 300 s at 5.0 MET
        let expected = CalorieEstimator.kcal(met: 3.5, weightKg: 70, minutes: 10) + CalorieEstimator.kcal(met: 5.0, weightKg: 70, minutes: 5)
        #expect(abs(kcal - expected) < 0.0001)
    }

    @Test func missingWeightOrTimeGivesNoEstimate() {
        let items = [CalorieEstimator.Item(met: 3.5, plannedSeconds: 600, completedFraction: 1)]
        #expect(CalorieEstimator.session(weightKg: nil, activeSeconds: 600, items: items) == nil)
        #expect(CalorieEstimator.session(weightKg: 70, activeSeconds: 0, items: items) == nil)
    }

    @Test func completedItemWithoutMETGivesNoEstimate() {
        let items = [
            CalorieEstimator.Item(met: 3.5, plannedSeconds: 600, completedFraction: 1),
            CalorieEstimator.Item(met: nil, plannedSeconds: 600, completedFraction: 0.2),
        ]
        #expect(CalorieEstimator.session(weightKg: 70, activeSeconds: 900, items: items) == nil)
    }

    @Test func skippedItemWithoutMETDoesNotBlock() {
        let items = [
            CalorieEstimator.Item(met: 3.5, plannedSeconds: 600, completedFraction: 1),
            CalorieEstimator.Item(met: nil, plannedSeconds: 600, completedFraction: 0),
        ]
        #expect(CalorieEstimator.session(weightKg: 70, activeSeconds: 600, items: items) != nil)
    }

    @Test func cardioUsesIntensityMET() throws {
        let seed = try SeedImporter.loadBundled().exercises.items
        let walk = try #require(seed.first { $0.id == "treadmill_walk" })
        let run = try #require(seed.first { $0.id == "treadmill_run" })
        let press = try #require(seed.first { $0.id == "chest_press" })
        #expect(CalorieEstimator.met(for: walk, intensity: .moderate) == 3.8)
        #expect(CalorieEstimator.met(for: walk, intensity: nil) == nil)
        #expect(CalorieEstimator.met(for: run, intensity: .moderate) == nil)
        #expect(CalorieEstimator.met(for: press, intensity: nil) == 3.5)
    }

    @Test func monthTotalCountsExcludedSessions() {
        let total = CalorieEstimator.month([100, nil, 50, nil])
        #expect(total == CalorieEstimator.MonthTotal(kcal: 150, estimatedSessions: 2, excludedSessions: 2))
    }
}

struct LocalDateTests {
    @Test func parsesAndFormats() {
        #expect(LocalDate("2026-11-28")?.string == "2026-11-28")
        #expect(LocalDate("2026-11-28")?.monthKey == "2026-11")
        #expect(LocalDate("2026-13-01") == nil)
        #expect(LocalDate("2026-11-31") == nil)
        #expect(LocalDate("2026-1-5") == nil)
    }

    @Test func leapYears() {
        #expect(LocalDate("2024-02-29") != nil)
        #expect(LocalDate("2026-02-29") == nil)
        #expect(LocalDate("2000-02-29") != nil)
        #expect(LocalDate("2100-02-29") == nil)
        #expect(LocalDate("2024-02-28")!.adding(days: 1).string == "2024-02-29")
        #expect(LocalDate("2026-02-28")!.adding(days: 1).string == "2026-03-01")
    }

    @Test func crossesMonthAndYear() {
        #expect(LocalDate("2026-12-31")!.adding(days: 1).string == "2027-01-01")
        #expect(LocalDate("2026-11-30")!.adding(days: 1).monthKey == "2026-12")
        #expect(LocalDate("2026-11-01")!.adding(days: -1).string == "2026-10-31")
        #expect(LocalDate("2026-12-07")!.lastOfMonth.string == "2026-12-31")
        #expect(LocalDate("2026-11-28")!.through(LocalDate("2026-12-02")!).count == 5)
    }

    @Test func isoWeekdayMondayToSunday() {
        #expect(LocalDate("2026-11-30")!.isoWeekday == 1)
        #expect(LocalDate("2026-11-28")!.isoWeekday == 6)
        #expect(LocalDate("2026-11-29")!.isoWeekday == 7)
        #expect(LocalDate("2026-12-07")!.isoWeekday == 1)
        #expect(LocalDate("2024-02-29")!.isoWeekday == 4)
    }

    @Test func dependsOnTimeZone() {
        let instant = Date(timeIntervalSince1970: 1_795_883_400) // 2026-11-28 16:30 UTC
        #expect(LocalDate(instant, in: TimeZone(identifier: "Asia/Taipei")!).string == "2026-11-29")
        #expect(LocalDate(instant, in: TimeZone(identifier: "America/Los_Angeles")!).string == "2026-11-28")
    }

    @Test func codesAsString() throws {
        let data = try JSONEncoder().encode([LocalDate("2026-11-28")!])
        #expect(String(decoding: data, as: UTF8.self) == #"["2026-11-28"]"#)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([LocalDate].self, from: Data(#"["2026-02-30"]"#.utf8)) }
    }
}

struct DayStatusTests {
    private let today = LocalDate("2026-12-10")!

    private func status(_ date: String, _ type: DayType = .training, session: SessionStatus? = nil, done: Int = 0, logged: Int? = nil, planned: Int = 6) -> DayStatus {
        let input = DayStatus.Input(date: LocalDate(date)!, dayType: type, sessionStatus: session, completeSets: done, loggedSets: logged ?? done, plannedSets: planned)
        return DayStatus.resolve(input, today: today)
    }

    @Test func derivesEachState() {
        #expect(status("2026-12-09", .rest) == .rest)
        #expect(status("2026-12-10") == .scheduled)
        #expect(status("2026-12-11") == .scheduled)
        #expect(status("2026-12-10", session: .inProgress, done: 2) == .inProgress)
        #expect(status("2026-12-09", session: .completed, done: 6) == .completed)
        #expect(status("2026-12-09", session: .partial, done: 2) == .partial)
        #expect(status("2026-12-09") == .missed)
        #expect(status("2026-12-09", session: .abandoned, done: 0) == .missed)
        // Cardio ended early: logged but not complete.
        #expect(status("2026-12-09", session: .partial, done: 5, logged: 6) == .partial)
    }
}

struct CompletionRateTests {
    private let today = LocalDate("2026-12-10")!

    private func day(_ date: String, _ status: DayStatus) -> (date: LocalDate, status: DayStatus) {
        (LocalDate(date)!, status)
    }

    @Test func restAndPartialAndToday() {
        let rate = CompletionRate.compute([
            day("2026-12-07", .completed),
            day("2026-12-08", .partial),
            day("2026-12-09", .rest),
            day("2026-12-10", .scheduled),
            day("2026-12-11", .scheduled),
        ], today: today)
        #expect(rate == CompletionRate(completed: 1, due: 2, partial: 1))
        #expect(rate.rate == 0.5)
    }

    @Test func todayCountsOnceCompleted() {
        let rate = CompletionRate.compute([day("2026-12-09", .missed), day("2026-12-10", .completed)], today: today)
        #expect(rate == CompletionRate(completed: 1, due: 2, partial: 0))
    }

    @Test func nothingDueShowsDash() {
        let rate = CompletionRate.compute([day("2026-12-10", .inProgress), day("2026-12-12", .scheduled)], today: today)
        #expect(rate.due == 0)
        #expect(rate.rate == nil)
    }
}
