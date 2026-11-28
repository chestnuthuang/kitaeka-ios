import SwiftData
import SwiftUI

struct TodayScreen: View {
    var onSettings: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var plans: [WorkoutPlan]
    @Query private var days: [WorkoutDay]
    @Query private var sessions: [WorkoutSession]
    @Query private var setLogs: [SetLog]
    @Query private var exercises: [Exercise]
    @Query(sort: \GymProfile.createdAt) private var gyms: [GymProfile]
    @Query private var profiles: [UserProfile]

    @State private var today = LocalDate(.now, in: .current)
    @State private var workoutSession: WorkoutSession?
    @State private var recordSession: WorkoutSession?
    @State private var errorMessage: String?
    @State private var choosingLocation = false
    @State private var generating = false
    @State private var shorteningDay: WorkoutDay?
    /// Mirrors `TodayLocationStore`, which SwiftUI does not observe.
    @State private var chosenLocation: TrainingLocation?
    @State private var pendingStart: PendingStart?

    /// A start waiting for the missing-equipment choices.
    private struct PendingStart: Identifiable {
        let day: WorkoutDay
        let location: TrainingLocation
        let entries: [MissingEquipmentSheet.Entry]
        var id: UUID { day.id }
    }

    var body: some View {
        ScreenScroll {
            ScreenHeader(title: "今日", subtitle: Date.now.dateLine, onSettings: onSettings)
            if let day = todayDay {
                locationCard
                if day.dayType == .rest {
                    EmptyStateView(systemImage: "moon.zzz", title: "今日休息", message: "好好休息，明天再練。")
                } else {
                    planCard(day)
                    itemList
                }
            } else {
                noPlan
            }
            if let errorMessage {
                Text(errorMessage)
                    .textRole(.secondary)
                    .foregroundStyle(Palette.danger)
            }
        }
        .safeAreaInset(edge: .bottom) { bottomButtons }
        .fullScreenCover(item: $workoutSession) { session in
            WorkoutScreen(session: session)
                .appAppearance()
        }
        .sheet(item: $recordSession) { session in
            SessionRecordView(session: session)
                .appAppearance()
        }
        .sheet(item: $shorteningDay) { day in
            shortenSheet(day).appAppearance()
        }
        .sheet(isPresented: $generating) {
            PlanGenerationSheet(model: PlanGenerationModel(context: context) { [context] in
                try PlanGenerationModel.openAIClient(context: context)
            })
            .appAppearance()
        }
        .sheet(isPresented: $choosingLocation) {
            LocationPickerSheet(current: currentLocation) { chooseLocation($0) }
                .appAppearance()
        }
        .sheet(item: $pendingStart) { pending in
            MissingEquipmentSheet(
                locationName: pending.location.name,
                entries: pending.entries,
                equipmentNames: equipmentNames,
                confirmTitle: "套用並開始",
                overTime: { swaps, skips in overTime(pending, swaps: swaps, skips: skips) },
                onApply: { swaps, skips in
                    pendingStart = nil
                    begin(pending.day, location: pending.location, swaps: swaps, skips: skips)
                },
                onCancel: { pendingStart = nil }
            )
            .appAppearance()
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
    }

    // MARK: Data

    private var exercisesByID: [String: Exercise] {
        Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Today's day from the active plan, or the day already trained today under an older version.
    private var todayDay: WorkoutDay? {
        let date = today.string
        let todays = days.filter { $0.localDate == date }
        let activeIDs = Set(plans.filter { $0.status == .active }.map(\.id))
        let trainedIDs = Set(sessions.compactMap(\.workoutDayID))
        return todays.first { trainedIDs.contains($0.id) } ?? todays.first { activeIDs.contains($0.planID) }
    }

    private func plan(for day: WorkoutDay) -> WorkoutPlan? {
        plans.first { $0.id == day.planID }
    }

    private func session(for day: WorkoutDay) -> WorkoutSession? {
        sessions.first { $0.workoutDayID == day.id }
    }

    private var gym: GymProfile? {
        gyms.first(where: \.isDefault) ?? gyms.first
    }

    @Query private var equipment: [Equipment]

    private var equipmentNames: [String: String] {
        Dictionary(equipment.map { ($0.id, $0.nameZh) }, uniquingKeysWith: { first, _ in first })
    }

    /// The running session's location, else the one chosen for today, else the default location. A saved
    /// location is read fresh so equipment edits apply.
    private var currentLocation: TrainingLocation? {
        if let day = todayDay, let session = session(for: day), session.status == .inProgress { return session.location }
        if let stored = chosenLocation {
            guard let gymID = stored.gymID else { return stored }
            if let saved = gyms.first(where: { $0.id == gymID }) { return GymStore.location(saved) }
        }
        return gym.map(GymStore.location)
    }

    /// The session's own snapshot once started, otherwise a preview from the plan.
    private func items(for day: WorkoutDay) -> [SessionItemSnapshot] {
        if let session = session(for: day) { return session.itemsSnapshot }
        let lookup = exercisesByID
        return day.orderedItems.map { WorkoutSessionService.snapshot($0, exercise: lookup[$0.exerciseID]) }
    }

    private func logs(for day: WorkoutDay) -> [SetLog] {
        guard let session = session(for: day) else { return [] }
        return setLogs.filter { $0.sessionID == session.id }
    }

    private func status(of day: WorkoutDay) -> DayStatus {
        let totals = SessionProgress.totals(items(for: day), logs: logs(for: day))
        let input = DayStatus.Input(
            date: today, dayType: day.dayType, sessionStatus: session(for: day)?.status,
            completeSets: totals.complete, loggedSets: totals.logged, plannedSets: totals.planned
        )
        return DayStatus.resolve(input, today: today)
    }

    private func refresh() {
        today = LocalDate(.now, in: .current)
        chosenLocation = TodayLocationStore.load(for: today)
        let lookup = exercisesByID
        do {
            try WorkoutSessionService(context: context).closeStaleSessions(today: today) { lookup[$0]?.isPerSide ?? false }
        } catch {
            errorMessage = "整理未結束的訓練失敗：\(error.localizedDescription)"
        }
    }

    // MARK: Sections

    private var noPlan: some View {
        VStack(alignment: .leading, spacing: 12) {
            EmptyStateView(
                systemImage: "calendar.badge.plus",
                title: "還沒有有效的課表",
                message: "寫下這個月的時間與限制，AI 會排出每週循環的課表。"
            )
            PrimaryButton("生成課表") { generating = true }
            SecondaryButton("使用示範課表") { loadDemo() }
            Text("示範課表是內建的範例，不是依你的條件產生的建議。")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    private var locationCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("今天地點")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
                Text(currentLocation?.name ?? "尚未設定")
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Palette.text)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button("切換") { choosingLocation = true }
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
                .frame(minWidth: Metrics.minTapSize, minHeight: Metrics.minTapSize)
                .accessibilityLabel("切換今天地點")
        }
        .cardStyle()
    }

    private func planCard(_ day: WorkoutDay) -> some View {
        let items = items(for: day).filter { !$0.isRemoved }
        let logs = logs(for: day)
        let completeItems = items.filter { SessionProgress.progress(of: $0, logs: logs).isComplete }.count
        let lookup = exercisesByID
        // Today's own items, so a shortened day shows its shorter time.
        let seconds = WorkoutTimeEstimator.seconds(for: items.filter { !$0.skipped }.map(\.planned)) { lookup[$0]?.isPerSide ?? false }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(day.title)
                    .textRole(.section)
                    .foregroundStyle(Palette.text)
                Spacer()
                if plan(for: day)?.isDemo == true { DemoBadge() }
            }
            Text(summary(minutes: seconds.map { Int((Double($0) / 60).rounded()) }, count: items.count, kcal: plannedKcal(day, seconds: seconds)))
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            ProgressBar(fraction: items.isEmpty ? 0 : Double(completeItems) / Double(items.count))
            Text("已完成 \(completeItems) / \(items.count)")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
        .cardStyle()
    }

    private func summary(minutes: Int?, count: Int, kcal: Double?) -> String {
        var parts = [minutes.map { "約 \($0) 分鐘" } ?? "時間無法估算", "\(count) 個動作"]
        if let kcal { parts.append("估算約 \(Int(kcal.rounded())) kcal") }
        return parts.joined(separator: "・")
    }

    /// Only when the profile has a weight and every item has a MET; otherwise nothing is shown.
    private func plannedKcal(_ day: WorkoutDay, seconds: Int?) -> Double? {
        guard let seconds, let weight = profiles.first?.weightKg else { return nil }
        let lookup = exercisesByID
        let items = day.orderedItems.map { item in
            CalorieEstimator.Item(
                met: lookup[item.exerciseID].flatMap { CalorieEstimator.met(for: $0.record, intensity: item.intensity) },
                plannedSeconds: WorkoutTimeEstimator.seconds(for: item, isPerSide: lookup[item.exerciseID]?.isPerSide ?? false) ?? 0,
                completedFraction: 1
            )
        }
        return CalorieEstimator.session(weightKg: weight, activeSeconds: seconds, items: items)
    }

    @ViewBuilder private var itemList: some View {
        if let day = todayDay {
            let logs = logs(for: day)
            VStack(spacing: 0) {
                ForEach(items(for: day)) { item in
                    let progress = SessionProgress.progress(of: item, logs: logs)
                    ExerciseRow(
                        title: item.rowTitle,
                        detail: item.rowDetail,
                        mark: item.isRemoved ? .removed : item.skipped ? .skipped : progress.isComplete ? .done : progress.logged > 0 ? .partial : .none,
                        note: item.isSwapped ? "替換自 \(exercisesByID[item.plannedExerciseID]?.nameZh ?? item.plannedExerciseID)" : nil
                    )
                    Divider().overlay(Palette.divider)
                }
            }
            if ![.completed, .rest].contains(status(of: day)) {
                Button("今天時間不足") { shorteningDay = day }
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Palette.primary)
                    .frame(minHeight: Metrics.minTapSize)
            }
        }
    }

    /// The minutes-left sheet with today's items, progress and limits (SPEC §8.8).
    private func shortenSheet(_ day: WorkoutDay) -> some View {
        let lookup = exercisesByID
        let logs = logs(for: day)
        let items = items(for: day)
        let complete = Dictionary(uniqueKeysWithValues: items.map { ($0.plannedItemID, SessionProgress.progress(of: $0, logs: logs).complete) })
        let policy = try? TrainingPolicy.loadBundled()
        let experience = profiles.first?.experience ?? .beginner
        return ShortenSheet(
            items: items,
            completeSets: complete,
            cardioMode: plan(for: day)?.constraintsSnapshot?.cardioMode ?? .optional,
            level: policy?.level(for: experience) ?? TrainingPolicy.fallbackLevel,
            minCooldownMinutes: policy?.minCooldownMinutes ?? 3,
            isPerSide: { lookup[$0]?.isPerSide ?? false },
            isCardio: { lookup[$0]?.category == .cardio }
        ) { shortened in
            do {
                let service = WorkoutSessionService(context: context)
                if let session = session(for: day) {
                    try service.applyShortened(session, items: shortened)
                } else {
                    try service.applyShortened(day, items: shortened)
                }
                errorMessage = nil
            } catch {
                errorMessage = "縮短失敗：\(error.localizedDescription)"
            }
        }
    }

    @ViewBuilder private var bottomButtons: some View {
        if let day = todayDay, day.dayType == .training {
            let status = status(of: day)
            VStack(spacing: 8) {
                switch status {
                case .scheduled:
                    PrimaryButton("開始訓練") { start(day) }
                case .inProgress:
                    PrimaryButton("繼續訓練") { start(day) }
                case .partial:
                    PrimaryButton("繼續訓練") { start(day) }
                    SecondaryButton("查看紀錄") { recordSession = session(for: day) }
                case .completed:
                    PrimaryButton("查看紀錄") { recordSession = session(for: day) }
                case .rest, .missed:
                    EmptyView()
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.vertical, 8)
            .background(Palette.background)
        }
    }

    // MARK: Actions

    private func loadDemo() {
        do {
            try DemoPlan.activate(in: context, now: .now, timeZone: .current)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func chooseLocation(_ location: TrainingLocation) {
        TodayLocationStore.save(location, for: today)
        chosenLocation = location
        // A session already under way moves with it; its unstarted items are checked when it reopens.
        if let day = todayDay, let session = session(for: day), session.status == .inProgress {
            do {
                try WorkoutSessionService(context: context).switchLocation(session, to: location)
            } catch {
                errorMessage = "切換地點失敗：\(error.localizedDescription)"
            }
        }
    }

    /// A day already started reopens as is; a new one is first checked against today's location (SPEC §8.9).
    private func start(_ day: WorkoutDay) {
        do {
            let location = try currentLocation ?? GymStore.location(GymStore.defaultGym(in: context, now: .now))
            if let session = session(for: day) {
                // Continuing today's session at the location chosen now; the workout screen checks what is left.
                if session.status != .inProgress {
                    try WorkoutSessionService(context: context).switchLocation(session, to: location)
                }
                begin(day, location: location)
                return
            }
            let stored = Dictionary(day.items.map { ($0.id, $0.alternativeExerciseIDs) }, uniquingKeysWith: { first, _ in first })
            let entries = MissingEquipmentCheck.entries(
                items(for: day), stored: stored, exercises: exercises.map(\.record),
                filter: MissingEquipmentCheck.filter(for: plan(for: day)), location: location, loggedItemIDs: []
            )
            if entries.isEmpty {
                begin(day, location: location)
            } else {
                pendingStart = PendingStart(day: day, location: location, entries: entries)
            }
        } catch {
            errorMessage = "無法開始訓練：\(error.localizedDescription)"
        }
    }

    private func begin(_ day: WorkoutDay, location: TrainingLocation, swaps: [UUID: ExerciseRecord] = [:], skips: Set<UUID> = []) {
        do {
            workoutSession = try WorkoutSessionService(context: context).start(
                day: day,
                planVersion: plan(for: day)?.version ?? 0,
                location: location,
                weightKg: profiles.first?.weightKg,
                exercises: exercisesByID,
                today: today,
                now: .now,
                swaps: swaps,
                skips: skips,
                swapDefaults: try TrainingPolicy.loadBundled().swapDefaults
            )
            errorMessage = nil
        } catch {
            errorMessage = "無法開始訓練：\(error.localizedDescription)"
        }
    }

    private func overTime(_ pending: PendingStart, swaps: [UUID: ExerciseRecord], skips: Set<UUID>) -> String? {
        guard let defaults = try? TrainingPolicy.loadBundled().swapDefaults else { return nil }
        return MissingEquipmentCheck.overTime(
            items(for: pending.day), swaps: swaps, skips: skips, exercises: exercises.map(\.record),
            budgetSeconds: pending.day.timeBudgetSeconds, defaults: defaults
        )
    }
}

extension Date {
    /// "11/28 星期六", shown next to the Today title.
    var dateLine: String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: self)
        let weekday = formatted(Date.FormatStyle(locale: Locale(identifier: "zh_Hant_TW")).weekday(.wide))
        return "\(parts.month ?? 0)/\(parts.day ?? 0) \(weekday)"
    }
}

#Preview("無課表") {
    TodayScreen(onSettings: {})
        .modelContainer(try! Persistence.makeContainer(inMemory: true))
}

#Preview("示範課表・深色・大字") {
    let container = try! Persistence.makeContainer(inMemory: true)
    try! SeedImporter.importIfNeeded(into: container.mainContext)
    try! DemoPlan.activate(in: container.mainContext, now: .now, timeZone: .current)
    return TodayScreen(onSettings: {})
        .modelContainer(container)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.xxxLarge)
}
