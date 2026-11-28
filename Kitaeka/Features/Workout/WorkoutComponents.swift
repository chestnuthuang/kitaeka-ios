import SwiftData
import SwiftUI

/// One set: actual reps and optional weight, then a check to log it (SPEC §5.2). Tapping a logged set undoes it.
struct SetRow: View {
    let index: Int
    let plannedReps: Int
    let log: SetLog?
    /// The previous set's weight in this session; empty otherwise (SPEC §5.2 重量預填).
    let prefillWeight: Double?
    let onDone: (Int, Double?) -> Void
    let onUndo: () -> Void

    @State private var repsText = ""
    @State private var weightText = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("第 \(index + 1) 組")
                .textRole(.body)
                .foregroundStyle(Palette.text)
                .fixedSize()
            Spacer(minLength: 4)
            if let log {
                Text(loggedText(log))
                    .textRole(.body)
                    .foregroundStyle(Palette.textSecondary)
            } else {
                field("次數", text: $repsText, unit: "下", keyboard: .numberPad)
                field("重量", text: $weightText, unit: "kg", keyboard: .decimalPad)
            }
            Button {
                if log == nil {
                    focused = false
                    onDone(Int(repsText) ?? plannedReps, Self.parseWeight(weightText))
                } else {
                    onUndo()
                }
            } label: {
                Image(systemName: log == nil ? "circle" : "checkmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(log == nil ? Palette.textSecondary : Palette.primary)
                    .frame(width: Metrics.minTapSize, height: Metrics.minTapSize)
            }
            .accessibilityLabel(log == nil ? "完成第 \(index + 1) 組" : "撤銷第 \(index + 1) 組")
        }
        .padding(.vertical, 6)
        .onAppear(perform: fill)
        .onChange(of: prefillWeight) { _, _ in fill() }
    }

    private func field(_ title: String, text: Binding<String>, unit: String, keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 2) {
            TextField(title, text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.center)
                .focused($focused)
                .frame(minWidth: 36, maxWidth: 56)
                .padding(.vertical, 8)
                .padding(.horizontal, 6)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.inputBorder, lineWidth: 1))
                .accessibilityLabel("第 \(index + 1) 組\(title)")
            Text(unit)
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
        }
        .textRole(.body)
    }

    private func fill() {
        guard log == nil else { return }
        if repsText.isEmpty { repsText = "\(plannedReps)" }
        if weightText.isEmpty, let prefillWeight { weightText = Self.format(prefillWeight) }
    }

    private func loggedText(_ log: SetLog) -> String {
        var parts = ["\(log.actualReps ?? plannedReps) 下"]
        if let weight = log.actualWeightKg { parts.append("\(Self.format(weight)) kg") }
        return parts.joined(separator: "・")
    }

    static func parseWeight(_ text: String) -> Double? {
        let value = Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    static func format(_ weight: Double) -> String {
        weight.rounded() == weight ? String(Int(weight)) : String(format: "%.1f", weight)
    }
}

/// Rest between sets: pause, skip, +15 s (SPEC §5.2).
struct RestTimerCard: View {
    let state: TimerState
    let onPause: () -> Void
    let onResume: () -> Void
    let onExtend: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(Countdown.isPaused(state) ? "休息（已暫停）" : "休息")
                    .textRole(.section)
                    .foregroundStyle(Palette.text)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let remaining = Countdown.remaining(state, now: timeline.date)
                    Text(PlanText.clock(remaining))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Palette.primary)
                        .accessibilityLabel("休息剩餘 \(remaining) 秒")
                }
            }
            HStack(spacing: 10) {
                if Countdown.isPaused(state) {
                    SecondaryButton("繼續", action: onResume)
                } else {
                    SecondaryButton("暫停", action: onPause)
                }
                SecondaryButton("+15 秒", action: onExtend)
                SecondaryButton("跳過", action: onSkip)
            }
        }
        .padding(Metrics.cardPadding)
        .background(Palette.tint, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
    }
}

/// Text steps and cautions; always shown, as there are no verified videos yet (SPEC §5.2).
struct InstructionsCard: View {
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !exercise.instructions.isEmpty {
                Text("步驟")
                    .textRole(.section)
                    .foregroundStyle(Palette.text)
                ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { number, step in
                    Text("\(number + 1). \(step)")
                        .textRole(.body)
                        .foregroundStyle(Palette.text)
                }
            }
            if !exercise.cautions.isEmpty {
                Text("注意事項")
                    .textRole(.section)
                    .foregroundStyle(Palette.text)
                    .padding(.top, 4)
                ForEach(exercise.cautions, id: \.self) { caution in
                    Label(caution, systemImage: "exclamationmark.triangle")
                        .textRole(.body)
                        .foregroundStyle(Palette.text)
                }
            }
            if exercise.reviewStatus != .reviewed {
                Text("示範資料，尚未檢核")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .cardStyle()
    }
}

/// What was actually done in a session. The full history list comes in step 6.
struct SessionRecordView: View {
    let session: WorkoutSession

    @Environment(\.dismiss) private var dismiss
    @Query private var logs: [SetLog]
    @Query private var exercises: [Exercise]

    init(session: WorkoutSession) {
        self.session = session
        let sessionID = session.id
        _logs = Query(filter: #Predicate<SetLog> { $0.sessionID == sessionID }, sort: \.index)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("狀態", value: statusTitle)
                    LabeledContent("地點", value: session.gymNameSnapshot)
                    LabeledContent("開始", value: session.startedAt.formatted(date: .omitted, time: .shortened))
                    LabeledContent("實際時間", value: session.endedAt == nil ? "進行中" : "\(session.activeSeconds / 60) 分鐘")
                    LabeledContent("估算熱量", value: session.estimatedKcal.map { "約 \(Int($0.rounded())) kcal" } ?? "無法估算")
                    if let feedback = session.feedback {
                        LabeledContent("感覺", value: feedback.title)
                    }
                } footer: {
                    if session.estimatedKcal == nil {
                        Text("缺少體重或動作的 MET 時不估算熱量。")
                    }
                }
                ForEach(session.itemsSnapshot) { item in
                    Section(item.rowTitle) {
                        let itemLogs = logs.filter { $0.plannedItemID == item.plannedItemID }
                        if item.isSwapped {
                            Text("替換自 \(exercises.first { $0.id == item.plannedExerciseID }?.nameZh ?? item.plannedExerciseID)").foregroundStyle(Palette.textSecondary)
                        }
                        if item.isRemoved {
                            Text("今天時間不足時移除").foregroundStyle(Palette.textSecondary)
                        } else if item.skipped {
                            Text("略過").foregroundStyle(Palette.textSecondary)
                        } else if itemLogs.isEmpty {
                            Text("未完成").foregroundStyle(Palette.textSecondary)
                        }
                        ForEach(itemLogs) { log in
                            LabeledContent("第 \(log.index + 1) 組", value: Self.describe(log, item: item))
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("訓練紀錄")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var statusTitle: String {
        switch session.status {
        case .inProgress: "進行中"
        case .completed: "完成"
        case .partial: "部分完成"
        case .abandoned: "未完成"
        }
    }

    static func describe(_ log: SetLog, item: SessionItemSnapshot) -> String {
        switch item.trackingMode {
        case .reps:
            var parts = ["\(log.actualReps ?? item.reps ?? 0) 下"]
            if let weight = log.actualWeightKg { parts.append("\(SetRow.format(weight)) kg") }
            return parts.joined(separator: "・")
        case .time:
            return PlanText.clock(log.actualDurationSeconds ?? 0)
        }
    }
}
