import SwiftData
import SwiftUI

/// Month calendar, this month's goal and limits, and the selected day (SPEC §5.3). Tapping a date only shows it.
struct PlanScreen: View {
    var onSettings: () -> Void

    @Query private var plans: [WorkoutPlan]
    @Query private var days: [WorkoutDay]
    @Query private var sessions: [WorkoutSession]
    @Query private var setLogs: [SetLog]
    @Query private var exercises: [Exercise]

    @State private var month = LocalDate(.now, in: .current).firstOfMonth
    @State private var selected = LocalDate(.now, in: .current)
    @State private var detailDay: WorkoutDay?
    @State private var generating = false
    @Environment(\.modelContext) private var context

    private var today: LocalDate { LocalDate(.now, in: .current) }

    var body: some View {
        ScreenScroll {
            ScreenHeader(title: "計畫", onSettings: onSettings)
            MonthSwitcher(month: $month)
            MonthlyCalendar(month: month, selected: $selected) { date in
                monthDays[date.string].map(status)
            }
            .cardStyle()
            if let plan = monthPlan {
                infoCard(plan)
            } else {
                EmptyStateView(systemImage: "calendar", title: "這個月還沒有課表", message: "有課表的月份會在月曆上標出訓練日。")
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton("生成／調整計畫") { generating = true }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 8)
                .background(Palette.background)
        }
        .onChange(of: month) { _, newMonth in
            selected = newMonth.monthKey == today.monthKey ? today : newMonth.firstOfMonth
        }
        .sheet(item: $detailDay) { day in
            DayDetailSheet(day: day, session: session(for: day), exercises: exercisesByID)
                .appAppearance()
        }
        .sheet(isPresented: $generating) {
            PlanGenerationSheet(model: PlanGenerationModel(context: context) { [context] in
                try PlanGenerationModel.openAIClient(context: context)
            })
            .appAppearance()
        }
    }

    // MARK: Data

    private var exercisesByID: [String: Exercise] {
        Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var monthDays: [String: WorkoutDay] {
        let key = month.monthKey
        let inMonth = days.filter { $0.localDate.hasPrefix(key) }
        return PlanCalendar.effectiveDays(inMonth, plans: plans, trainedDayIDs: Set(sessions.compactMap(\.workoutDayID)))
    }

    /// The active plan of the month, else its newest version.
    private var monthPlan: WorkoutPlan? {
        let candidates = plans.filter { $0.monthKey == month.monthKey }
        return candidates.first { $0.status == .active } ?? candidates.max { $0.version < $1.version }
    }

    private func session(for day: WorkoutDay) -> WorkoutSession? {
        sessions.first { $0.workoutDayID == day.id }
    }

    private func status(_ day: WorkoutDay) -> DayStatus {
        let session = session(for: day)
        return PlanCalendar.status(of: day, session: session, logs: setLogs.filter { $0.sessionID == session?.id }, today: today)
    }

    // MARK: Info

    private func infoCard(_ plan: WorkoutPlan) -> some View {
        let constraints = plan.constraintsSnapshot
        let planDays = days.filter { $0.planID == plan.id }
        let trainingWeekdays = Set(planDays.filter { $0.dayType == .training }.compactMap { LocalDate($0.localDate)?.isoWeekday })
        return VStack(spacing: 0) {
            if plan.isDemo {
                HStack { DemoBadge(); Spacer() }.padding(.vertical, 8)
            }
            infoRow("本月目標", constraints.map { $0.goals.map(\.title).joined(separator: "、") } ?? "—")
            Divider().overlay(Palette.divider)
            infoRow("限制", constraints.map(Self.limitsText) ?? "—")
            Divider().overlay(Palette.divider)
            infoRow("每週循環", "練 \(trainingWeekdays.count) 休 \(7 - trainingWeekdays.count)")
            Divider().overlay(Palette.divider)
            selectedRow
        }
        .padding(.horizontal, Metrics.cardPadding)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).textRole(.body).foregroundStyle(Palette.text)
            Spacer(minLength: 12)
            Text(value)
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var selectedRow: some View {
        let label = "\(selected.month)/\(selected.day)"
        if let day = monthDays[selected.string] {
            Button {
                detailDay = day
            } label: {
                HStack {
                    Text("\(label) \(day.dayType == .rest ? "休息" : day.title)")
                        .textRole(.body)
                        .foregroundStyle(Palette.text)
                    Spacer()
                    if day.dayType == .training {
                        Text(minutesText(day)).textRole(.secondary).foregroundStyle(Palette.textSecondary)
                    }
                    Image(systemName: "chevron.right").foregroundStyle(Palette.textSecondary)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("查看這天的內容")
        } else {
            infoRow(label, "沒有課表")
        }
    }

    private func minutesText(_ day: WorkoutDay) -> String {
        let lookup = exercisesByID
        guard let seconds = WorkoutTimeEstimator.seconds(for: day.orderedItems, isPerSide: { lookup[$0]?.isPerSide ?? false }) else { return "" }
        return "約 \(Int((Double(seconds) / 60).rounded())) 分"
    }

    /// 「平日 30 分・週末 60 分・週三休」when every weekday and weekend day trains, otherwise the training days
    /// grouped by minutes, e.g.「週五、六、日 60 分・週一、二、三、四休」.
    nonisolated static func limitsText(_ constraints: ConstraintsSnapshot) -> String {
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        let limits = constraints.weekdayTimeLimits
        let rest = (1...7).filter { limits[$0 - 1] == 0 || constraints.requiredRestDays.contains($0) }
        let training = (1...7).filter { !rest.contains($0) }
        let weekday = Set((1...5).filter(training.contains).map { limits[$0 - 1] })
        let weekend = Set((6...7).filter(training.contains).map { limits[$0 - 1] })
        var parts: [String] = []
        // The 平日／週末 shorthand only when it hides no rest day except at most one midweek.
        if weekday.count == 1, weekend.count == 1, (1...5).filter(rest.contains).count <= 1, !(6...7).contains(where: rest.contains) {
            parts = ["平日 \(weekday.first!) 分", "週末 \(weekend.first!) 分"]
        } else {
            var groups: [(minutes: Int, days: [Int])] = []
            for day in training {
                if let index = groups.firstIndex(where: { $0.minutes == limits[day - 1] }) {
                    groups[index].days.append(day)
                } else {
                    groups.append((limits[day - 1], [day]))
                }
            }
            parts = groups.map { "週" + $0.days.map { names[$0 - 1] }.joined(separator: "、") + " \($0.minutes) 分" }
        }
        if !rest.isEmpty {
            parts.append("週" + rest.map { names[$0 - 1] }.joined(separator: "、") + "休")
        }
        return parts.joined(separator: "・")
    }
}

/// What a day holds; its record once trained.
struct DayDetailSheet: View {
    let day: WorkoutDay
    let session: WorkoutSession?
    let exercises: [String: Exercise]

    @Environment(\.dismiss) private var dismiss
    @Query private var logs: [SetLog]

    var body: some View {
        NavigationStack {
            List {
                if day.dayType == .rest {
                    Text("這天休息。").foregroundStyle(Palette.textSecondary)
                } else {
                    Section {
                        ForEach(items) { item in
                            let progress = SessionProgress.progress(of: item, logs: sessionLogs)
                            ExerciseRow(
                                title: item.rowTitle,
                                detail: item.rowDetail,
                                mark: item.skipped ? .skipped : progress.isComplete ? .done : progress.logged > 0 ? .partial : .none,
                                note: item.isSwapped ? "替換自 \(exercises[item.plannedExerciseID]?.nameZh ?? item.plannedExerciseID)" : nil
                            )
                        }
                    }
                    if let session {
                        Section {
                            NavigationLink("查看訓練紀錄") { SessionRecordView(session: session) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var title: String {
        let date = LocalDate(day.localDate)
        let label = date.map { "\($0.month)/\($0.day)" } ?? day.localDate
        return "\(label) \(day.dayType == .rest ? "休息" : day.title)"
    }

    private var items: [SessionItemSnapshot] {
        session?.itemsSnapshot ?? day.orderedItems.map { WorkoutSessionService.snapshot($0, exercise: exercises[$0.exerciseID]) }
    }

    private var sessionLogs: [SetLog] {
        guard let session else { return [] }
        return logs.filter { $0.sessionID == session.id }
    }
}
