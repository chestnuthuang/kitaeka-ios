import Charts
import SwiftData
import SwiftUI

/// Monthly statistics and history (SPEC §5.5). Shows only what was recorded; empty values read「—」or 0 with a note.
struct ProgressScreen: View {
    @Query private var plans: [WorkoutPlan]
    @Query private var days: [WorkoutDay]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var setLogs: [SetLog]

    @State private var month = LocalDate(.now, in: .current).firstOfMonth
    @State private var recordSession: WorkoutSession?

    private var today: LocalDate { LocalDate(.now, in: .current) }

    var body: some View {
        ScreenScroll {
            ScreenHeader(title: "紀錄")
            MonthSwitcher(month: $month)
            metrics
            weeklyChart
            history
        }
        .sheet(item: $recordSession) { session in
            SessionRecordView(session: session)
                .appAppearance()
        }
    }

    // MARK: Data

    private var monthSessions: [WorkoutSession] {
        sessions.filter { $0.localDate.hasPrefix(month.monthKey) }
    }

    private var summary: MonthSummary {
        let key = month.monthKey
        let trained = Set(sessions.compactMap(\.workoutDayID))
        let effective = PlanCalendar.effectiveDays(days.filter { $0.localDate.hasPrefix(key) }, plans: plans, trainedDayIDs: trained)
        let dayStates = effective.values.compactMap { day -> MonthSummary.Day? in
            guard let date = LocalDate(day.localDate) else { return nil }
            let session = sessions.first { $0.workoutDayID == day.id }
            let logs = setLogs.filter { $0.sessionID == session?.id }
            return MonthSummary.Day(date: date, status: PlanCalendar.status(of: day, session: session, logs: logs, today: today))
        }
        let records = monthSessions.compactMap { session -> MonthSummary.Session? in
            LocalDate(session.localDate).map {
                .init(date: $0, status: session.status, activeSeconds: session.activeSeconds, estimatedKcal: session.estimatedKcal)
            }
        }
        return MonthSummary.make(month: month, today: today, days: dayStates, sessions: records)
    }

    // MARK: Sections

    private var metrics: some View {
        let summary = summary
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            MetricCard(
                title: "完整完成",
                value: "\(summary.completedDays) 次",
                caption: summary.partialDays > 0 ? "另有部分完成 \(summary.partialDays) 次" : "所有組數都完成的訓練日"
            )
            MetricCard(title: "訓練時間", value: "\(summary.minutes) 分", caption: "實際紀錄")
            MetricCard(title: "估算熱量", value: kcalValue(summary.kcal), caption: kcalCaption(summary.kcal))
            MetricCard(
                title: "完成率",
                value: summary.completion.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—",
                caption: summary.completion.due == 0 ? "還沒有應執行的訓練日" : "\(summary.completion.completed) / \(summary.completion.due) 訓練日"
            )
        }
    }

    private func kcalValue(_ total: CalorieEstimator.MonthTotal) -> String {
        total.estimatedSessions == 0 ? "—" : "約 \(Int(total.kcal.rounded()).formatted())"
    }

    private func kcalCaption(_ total: CalorieEstimator.MonthTotal) -> String {
        if total.estimatedSessions == 0 {
            return total.excludedSessions == 0 ? "還沒有訓練紀錄" : "無法估算（缺體重或 MET）"
        }
        let base = "kcal・含靜息"
        return total.excludedSessions > 0 ? "\(base)・另有 \(total.excludedSessions) 次未納入" : base
    }

    private var weeklyChart: some View {
        let weeks = summary.weeks
        return VStack(alignment: .leading, spacing: 10) {
            Text("每週訓練分鐘")
                .textRole(.section)
                .foregroundStyle(Palette.text)
            Chart(weeks, id: \.start) { week in
                BarMark(
                    x: .value("週", "\(week.start.month)/\(week.start.day)"),
                    y: .value("分鐘", week.minutes),
                    width: .ratio(0.5)
                )
                .foregroundStyle(Palette.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .annotation(position: .top) {
                    Text("\(week.minutes)")
                        .textRole(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 180)
            .accessibilityLabel("每週訓練分鐘")
            .accessibilityValue(weeks.map { "\($0.start.month)/\($0.start.day) 起 \($0.minutes) 分鐘" }.joined(separator: "，"))
            if weeks.allSatisfy({ $0.minutes == 0 }) {
                Text("這個月還沒有訓練紀錄，所以都是 0。")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .cardStyle()
    }

    @ViewBuilder private var history: some View {
        Text("歷史紀錄")
            .textRole(.section)
            .foregroundStyle(Palette.text)
        let records = monthSessions
        if records.isEmpty {
            Text("這個月還沒有訓練。")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
        } else {
            VStack(spacing: 0) {
                ForEach(records) { session in
                    Button {
                        recordSession = session
                    } label: {
                        historyRow(session)
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Palette.divider)
                }
            }
        }
    }

    private func historyRow(_ session: WorkoutSession) -> some View {
        let date = LocalDate(session.localDate)
        let title = days.first { $0.id == session.workoutDayID }?.title ?? "訓練"
        return HStack(spacing: 12) {
            Text(date.map { "\($0.month)/\($0.day)" } ?? session.localDate)
                .textRole(.body)
                .monospacedDigit()
                .foregroundStyle(Palette.text)
            Text(title).textRole(.body).foregroundStyle(Palette.text)
            Text(([Self.statusText(session.status)] + [session.feedback?.title].compactMap { $0 }).joined(separator: "・"))
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            Text(session.endedAt == nil ? "進行中" : "\(session.activeSeconds / 60) 分")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            Image(systemName: "chevron.right").foregroundStyle(Palette.textSecondary)
        }
        .frame(minHeight: Metrics.minTapSize)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    static func statusText(_ status: SessionStatus) -> String {
        switch status {
        case .inProgress: "進行中"
        case .completed: "完成"
        case .partial: "部分完成"
        case .abandoned: "未完成"
        }
    }
}

#Preview {
    ProgressScreen()
        .modelContainer(try! Persistence.makeContainer(inMemory: true))
}
