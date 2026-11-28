import AudioToolbox
import SwiftData
import SwiftUI
import UIKit

/// The full-screen workout (SPEC §5.2). Every set and timer change is saved at once, so leaving or relaunching
/// the app resumes where it was.
struct WorkoutScreen: View {
    let session: WorkoutSession

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var logs: [SetLog]
    @Query private var exercises: [Exercise]
    @Query private var equipment: [Equipment]
    @Query private var plans: [WorkoutPlan]
    @Query private var days: [WorkoutDay]

    @State private var index: Int
    @State private var errorMessage: String?
    @State private var confirmingPartialEnd = false
    @State private var idleEndChoice: Date?
    @State private var swapping = false
    @State private var choosingLocation = false
    @State private var missingEntries: [MissingEquipmentSheet.Entry]?
    @State private var askingFeedback = false

    init(session: WorkoutSession) {
        self.session = session
        let sessionID = session.id
        _logs = Query(filter: #Predicate<SetLog> { $0.sessionID == sessionID }, sort: \.index)
        // Open on the item the timer belongs to, else the first one not yet logged.
        let timerItem = session.timerState.flatMap { state in session.itemsSnapshot.firstIndex { $0.plannedItemID == state.plannedItemID } }
        _index = State(initialValue: timerItem ?? 0)
    }

    /// Today's items, without those removed when today was shortened.
    private var items: [SessionItemSnapshot] { session.itemsSnapshot.filter { !$0.isRemoved } }
    private var item: SessionItemSnapshot { items[index] }
    private var service: WorkoutSessionService { WorkoutSessionService(context: context) }

    private var exercise: Exercise? {
        exercises.first { $0.id == item.performedExerciseID }
    }

    private var itemLogs: [SetLog] {
        logs.filter { $0.plannedItemID == item.plannedItemID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                titleBlock
                if let timer = session.timerState, timer.kind == .rest {
                    RestTimerCard(
                        state: timer,
                        onPause: { updateTimer(Countdown.pause(timer, now: .now)) },
                        onResume: { updateTimer(Countdown.resume(timer, now: .now)) },
                        onExtend: { updateTimer(Countdown.extend(timer, by: 15, now: .now)) },
                        onSkip: { updateTimer(nil) }
                    )
                }
                if item.skipped {
                    Text("這個動作已略過，不算完成。")
                        .textRole(.body)
                        .foregroundStyle(Palette.textSecondary)
                        .cardStyle()
                } else {
                    switch item.trackingMode {
                    case .reps: repsContent
                    case .time: timedContent
                    }
                }
                swapButton
                if let exercise { InstructionsCard(exercise: exercise) }
                if let errorMessage {
                    Text(errorMessage)
                        .textRole(.secondary)
                        .foregroundStyle(Palette.danger)
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .background(Palette.background)
        // Pinned so it never scrolls under the status bar.
        .safeAreaInset(edge: .top, spacing: 0) {
            topBar
                .padding(.horizontal, Metrics.screenPadding)
                .background(Palette.background)
        }
        .safeAreaInset(edge: .bottom) { navigationBar }
        .task(id: session.timerState) { await waitForTimer() }
        .onAppear {
            if session.timerState == nil, let next = items.firstIndex(where: { !progress($0).isComplete && !$0.skipped }) {
                index = next
            }
            UIApplication.shared.isIdleTimerDisabled = true
            fillLegacyEquipment()
            checkMissingEquipment()
        }
        .sheet(isPresented: $swapping) {
            SwapSheet(
                item: item,
                options: swapOptions,
                equipmentNames: equipmentNames,
                removableEquipment: exercise?.equipmentIDs.filter { $0 != Equipment.bodyweightID } ?? [],
                onChoose: swap
            )
            .appAppearance()
        }
        .sheet(isPresented: $choosingLocation) {
            LocationPickerSheet(current: session.location) { location in
                perform { try service.switchLocation(session, to: location) }
                checkMissingEquipment()
            }
            .appAppearance()
        }
        .sheet(isPresented: Binding(get: { missingEntries != nil }, set: { if !$0 { missingEntries = nil } })) {
            if let entries = missingEntries {
                MissingEquipmentSheet(
                    locationName: session.gymNameSnapshot,
                    entries: entries,
                    equipmentNames: equipmentNames,
                    confirmTitle: "套用",
                    overTime: { swaps, skips in
                        guard let defaults = try? TrainingPolicy.loadBundled().swapDefaults else { return nil }
                        return MissingEquipmentCheck.overTime(
                            items, swaps: swaps, skips: skips, exercises: exercises.map(\.record),
                            budgetSeconds: sessionDay?.timeBudgetSeconds ?? 0, defaults: defaults
                        )
                    },
                    onApply: { swaps, skips in
                        missingEntries = nil
                        apply(swaps: swaps, skips: skips)
                    },
                    onCancel: { missingEntries = nil }
                )
                .appAppearance()
            }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("還有動作沒完成", isPresented: $confirmingPartialEnd, titleVisibility: .visible) {
            Button("以部分完成結束", role: .destructive) { end() }
            Button("繼續訓練", role: .cancel) {}
        } message: {
            Text("已完成的組數會保留。今天之內還可以從「今日」繼續。")
        }
        .confirmationDialog("今天練起來感覺如何？", isPresented: $askingFeedback, titleVisibility: .visible) {
            ForEach(Feedback.allCases, id: \.self) { feedback in
                Button(feedback.title) { saveFeedback(feedback) }
            }
            Button("不填", role: .cancel) { dismiss() }
        } message: {
            Text("下次生成課表時會參考；單次回饋不會自動加重或改課表。")
        }
        .alert("確認訓練時長", isPresented: Binding(get: { idleEndChoice != nil }, set: { if !$0 { idleEndChoice = nil } })) {
            if let last = idleEndChoice {
                Button("算到 \(last.formatted(date: .omitted, time: .shortened))") { finish(at: last) }
                Button("算到現在") { finish(at: .now) }
            }
        } message: {
            Text("已經超過 15 分鐘沒有操作。結束時間要算到最後一次記錄，還是現在？")
        }
    }

    // MARK: Header

    private var topBar: some View {
        HStack(spacing: 20) {
            Button {
                dismiss()
            } label: {
                Label("返回", systemImage: "chevron.left")
                    .textRole(.body, weight: .semibold)
                    .frame(minHeight: Metrics.minTapSize)
            }
            .foregroundStyle(Palette.primary)
            .accessibilityHint("訓練會保留，可以從今日繼續")
            Text("\(index + 1) / \(items.count)")
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
                .accessibilityLabel("第 \(index + 1) 個動作，共 \(items.count) 個")
            Spacer()
            Button {
                choosingLocation = true
            } label: {
                Label(session.gymNameSnapshot, systemImage: "mappin.and.ellipse")
                    .textRole(.secondary)
                    .lineLimit(1)
                    .frame(minHeight: Metrics.minTapSize)
            }
            .foregroundStyle(Palette.primary)
            .accessibilityLabel("地點：\(session.gymNameSnapshot)，點兩下切換")
        }
    }

    /// Swapping is for items not started yet; logged sets stay with the exercise they were done on.
    @ViewBuilder private var swapButton: some View {
        if progress(item).logged == 0 {
            SecondaryButton(item.skipped ? "改做備用動作" : "沒有這台器材／被占用") { swapping = true }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(roleTitle)
                .textRole(.caption, weight: .semibold)
                .foregroundStyle(Palette.secondary)
            Text(item.nameZh)
                .textRole(.title)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            Text([item.nameEn, exerciseEquipment].filter { !$0.isEmpty }.joined(separator: "・"))
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    private var roleTitle: String {
        switch item.role {
        case .warmup: "暖身"
        case .main: "主項"
        case .cooldown: "收操"
        }
    }

    private var equipmentNames: [String: String] {
        Dictionary(equipment.map { ($0.id, $0.nameZh) }, uniquingKeysWith: { first, _ in first })
    }

    private var exerciseEquipment: String {
        guard let exercise else { return "" }
        return exercise.equipmentIDs.compactMap { equipmentNames[$0] }.joined(separator: "＋")
    }

    // MARK: Reps

    @ViewBuilder private var repsContent: some View {
        ExerciseImagesView(images: exercise?.images ?? [])
        HStack(spacing: 10) {
            MetricCard(title: "組數", value: "\(item.sets)")
            MetricCard(title: item.isPerSide(exercise) ? "每側次數" : "次數", value: "\(item.reps ?? 0)")
            MetricCard(title: "休息", value: "\(item.restSeconds) 秒")
        }
        VStack(spacing: 0) {
            ForEach(0..<item.sets, id: \.self) { setIndex in
                SetRow(
                    index: setIndex,
                    plannedReps: item.reps ?? 0,
                    log: itemLogs.first { $0.index == setIndex },
                    prefillWeight: itemLogs.first { $0.index == setIndex - 1 }?.actualWeightKg,
                    onDone: { reps, weight in completeSet(setIndex, reps: reps, weight: weight) },
                    onUndo: { undoSet(setIndex) }
                )
                .id("\(item.plannedItemID)-\(setIndex)")
                if setIndex < item.sets - 1 { Divider().overlay(Palette.divider) }
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
    }

    // MARK: Timed

    /// The first set of this item not yet logged; nil when all are.
    private var currentTimedSet: Int? {
        (0..<item.sets).first { setIndex in !itemLogs.contains { $0.index == setIndex } }
    }

    private var itemTimer: TimerState? {
        guard let timer = session.timerState, timer.kind == .exercise, timer.plannedItemID == item.plannedItemID else { return nil }
        return timer
    }

    @ViewBuilder private var timedContent: some View {
        let duration = item.durationSeconds ?? 0
        if let images = exercise?.images, !images.isEmpty {
            ExerciseImagesView(images: images, height: 180)
        }
        VStack(spacing: 8) {
            Text(currentTimedSet == nil ? "已完成" : "剩餘時間")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let remaining = itemTimer.map { Countdown.remaining($0, now: timeline.date) } ?? (currentTimedSet == nil ? 0 : duration)
                Text(PlanText.clock(remaining))
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Palette.text)
                    .minimumScaleFactor(0.5)
                    .accessibilityLabel("剩餘 \(remaining / 60) 分 \(remaining % 60) 秒")
            }
            Text(item.sets > 1 ? "第 \((currentTimedSet ?? item.sets - 1) + 1) / \(item.sets) 組・每組 \(PlanText.clock(duration))" : "目標 \(PlanText.detail(trackingMode: .time, sets: 1, reps: nil, durationSeconds: duration))")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .cardStyle()

        if let intensity = item.intensity {
            VStack(alignment: .leading, spacing: 6) {
                Text("強度：\(intensity.title)")
                    .textRole(.section)
                    .foregroundStyle(Palette.text)
                Text(intensity.talkTest)
                    .textRole(.body)
                    .foregroundStyle(Palette.textSecondary)
            }
            .cardStyle()
        }

        if let setIndex = currentTimedSet {
            if let timer = itemTimer {
                if Countdown.isPaused(timer) {
                    PrimaryButton("繼續") { updateTimer(Countdown.resume(timer, now: .now)) }
                } else {
                    PrimaryButton("暫停") { updateTimer(Countdown.pause(timer, now: .now)) }
                }
                Button("提早完成") { finishTimedSet(setIndex, timer: timer) }
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Palette.primary)
                    .frame(minHeight: Metrics.minTapSize)
            } else {
                PrimaryButton("開始") {
                    updateTimer(Countdown.start(.exercise, item: item.plannedItemID, setIndex: setIndex, seconds: duration, now: .now))
                }
            }
        } else {
            timedSummary
        }
    }

    private var timedSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(itemLogs) { log in
                HStack {
                    Text(item.sets > 1 ? "第 \(log.index + 1) 組" : "實際時間")
                    Spacer()
                    Text(PlanText.clock(log.actualDurationSeconds ?? 0))
                        .monospacedDigit()
                    if (log.actualDurationSeconds ?? 0) < (item.durationSeconds ?? 0) {
                        Text("未達目標")
                            .textRole(.caption)
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                .textRole(.body)
                .foregroundStyle(Palette.text)
            }
            Button("撤銷，重新計時") {
                (0..<item.sets).forEach(undoSet)
            }
            .textRole(.body, weight: .semibold)
            .foregroundStyle(Palette.primary)
            .frame(minHeight: Metrics.minTapSize)
        }
        .cardStyle()
    }

    // MARK: Bottom

    private var navigationBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                SecondaryButton("上一個") { move(-1) }
                    .disabled(index == 0)
                    .opacity(index == 0 ? 0.4 : 1)
                SecondaryButton("下一個") { move(1) }
                    .disabled(index == items.count - 1)
                    .opacity(index == items.count - 1 ? 0.4 : 1)
            }
            Button("結束訓練", action: requestEnd)
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
                .frame(minHeight: Metrics.minTapSize)
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.top, 8)
        .background(Palette.background)
    }

    // MARK: Swaps

    private var sessionDay: WorkoutDay? {
        days.first { $0.id == session.workoutDayID }
    }

    private var filter: ExerciseFilter {
        MissingEquipmentCheck.filter(for: plans.first { $0.id == sessionDay?.planID })
    }

    private var storedAlternatives: [UUID: [String]] {
        Dictionary((sessionDay?.items ?? []).map { ($0.id, $0.alternativeExerciseIDs) }, uniquingKeysWith: { first, _ in first })
    }

    private var swapOptions: [ExerciseRecord] {
        guard let exercise else { return [] }
        return AlternativeFinder.suggestions(
            for: exercise.record, role: item.role, stored: storedAlternatives[item.plannedItemID] ?? [],
            in: exercises.map(\.record), filter: filter, equipment: session.location.equipment
        )
    }

    /// Sessions started before locations were recorded have no equipment list; use their location's current one
    /// rather than treating everything as missing.
    private func fillLegacyEquipment() {
        guard session.equipmentIDsSnapshot.isEmpty, let gymID = session.gymID,
              let gym = try? context.fetch(FetchDescriptor<GymProfile>(predicate: #Predicate { $0.id == gymID })).first else { return }
        perform { try service.switchLocation(session, to: GymStore.location(gym)) }
    }

    /// Items not yet started that this location cannot do (SPEC §8.10).
    private func checkMissingEquipment() {
        let entries = MissingEquipmentCheck.entries(
            items, stored: storedAlternatives, exercises: exercises.map(\.record), filter: filter,
            location: session.location, loggedItemIDs: Set(logs.map(\.plannedItemID))
        )
        missingEntries = entries.isEmpty ? nil : entries
    }

    private func apply(swaps: [UUID: ExerciseRecord], skips: Set<UUID>) {
        perform {
            try service.apply(session, swaps: swaps, skips: skips, defaults: TrainingPolicy.loadBundled().swapDefaults)
        }
    }

    /// Busy equipment swaps for today only;「這裡沒有這台」also takes it off the location (SPEC §8.9 訓練中).
    private func swap(to option: ExerciseRecord?, removeFromLocation: Bool) {
        let current = item
        if removeFromLocation, let exercise {
            let removed = exercise.equipmentIDs.filter { $0 != Equipment.bodyweightID }
            perform {
                try GymStore.removeEquipment(removed, fromGym: session.gymID, in: context)
                var location = session.location
                location.equipmentIDs.removeAll { removed.contains($0) }
                try service.switchLocation(session, to: location)
            }
        }
        if let option {
            apply(swaps: [current.plannedItemID: option], skips: [])
        } else {
            apply(swaps: [:], skips: [current.plannedItemID])
        }
    }

    // MARK: Actions

    private func progress(_ item: SessionItemSnapshot) -> ItemProgress {
        SessionProgress.progress(of: item, logs: logs)
    }

    private func move(_ step: Int) {
        index = min(max(index + step, 0), items.count - 1)
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
        } catch {
            errorMessage = "儲存失敗：\(error.localizedDescription)"
        }
    }

    private func updateTimer(_ timer: TimerState?) {
        perform { try service.setTimer(session, timer) }
    }

    private func completeSet(_ setIndex: Int, reps: Int, weight: Double?) {
        perform {
            try service.logSet(session, item: item.plannedItemID, index: setIndex, reps: reps, weightKg: weight, now: .now)
            afterSet(setIndex)
        }
    }

    private func finishTimedSet(_ setIndex: Int, timer: TimerState) {
        let elapsed = (item.durationSeconds ?? 0) - Countdown.remaining(timer, now: .now)
        perform {
            try service.logSet(session, item: item.plannedItemID, index: setIndex, durationSeconds: max(elapsed, 0), now: .now)
            try service.setTimer(session, nil)
            afterSet(setIndex)
        }
    }

    /// Rest between sets; the last set has none and moves on to the next item.
    private func afterSet(_ setIndex: Int) {
        let isLastSet = setIndex >= item.sets - 1
        if !isLastSet, item.restSeconds > 0 {
            updateTimer(Countdown.start(.rest, item: item.plannedItemID, setIndex: setIndex, seconds: item.restSeconds, now: .now))
        } else if isLastSet, progress(item).logged >= item.sets, index < items.count - 1 {
            index += 1
        }
    }

    private func undoSet(_ setIndex: Int) {
        perform {
            try service.undoSet(session, item: item.plannedItemID, index: setIndex)
            if let timer = session.timerState, timer.plannedItemID == item.plannedItemID {
                try service.setTimer(session, nil)
            }
        }
    }

    /// Sleeps until the running timer ends, then finishes it. Returns at once for a timer already past its end.
    private func waitForTimer() async {
        guard let timer = session.timerState, let end = timer.targetEndAt else { return }
        let wait = end.timeIntervalSinceNow
        if wait > 0 {
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
        }
        guard session.timerState == timer else { return }
        // Only alert for a timer that ended just now, not one found long over after reopening the app.
        if Date.now.timeIntervalSince(end) < 3 { alertTimerEnd() }

        switch timer.kind {
        case .rest:
            updateTimer(nil)
        case .exercise:
            guard let itemIndex = items.firstIndex(where: { $0.plannedItemID == timer.plannedItemID }) else { return updateTimer(nil) }
            let timedItem = items[itemIndex]
            perform {
                try service.logSet(session, item: timedItem.plannedItemID, index: timer.setIndex, durationSeconds: timedItem.durationSeconds, now: end)
                try service.setTimer(session, nil)
                if itemIndex == index { afterSet(timer.setIndex) }
            }
        }
    }

    /// Foreground only (SPEC §5.2); background alerts are not part of the MVP.
    private func alertTimerEnd() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(1007)
    }

    private func requestEnd() {
        let totals = SessionProgress.totals(items, logs: logs)
        if totals.complete < totals.planned {
            confirmingPartialEnd = true
        } else {
            end()
        }
    }

    private func end() {
        do {
            let last = try service.lastActivity(session)
            if Date.now.timeIntervalSince(last) > WorkoutSessionService.idleConfirmationSeconds {
                idleEndChoice = last
            } else {
                finish(at: .now)
            }
        } catch {
            errorMessage = "結束失敗：\(error.localizedDescription)"
        }
    }

    private func saveFeedback(_ feedback: Feedback) {
        perform { try service.setFeedback(session, feedback) }
        dismiss()
    }

    private func finish(at endedAt: Date) {
        let lookup = Dictionary(exercises.map { ($0.id, $0.isPerSide) }, uniquingKeysWith: { first, _ in first })
        perform {
            try service.finish(session, endedAt: endedAt) { lookup[$0] ?? false }
            askingFeedback = true
        }
    }
}

extension SessionItemSnapshot {
    func isPerSide(_ exercise: Exercise?) -> Bool {
        exercise?.isPerSide ?? false
    }
}
