import SwiftData
import SwiftUI

/// 本月限制 → 確認條件 → 生成中 → 預覽 → 確認啟用 (SPEC §5.3, docs/ui/07–09).
struct PlanGenerationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: PlanGenerationModel

    init(model: PlanGenerationModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.step {
                case .text: ConstraintsTextStep(model: model)
                case .working(let message): WorkingStep(message: message) { model.cancel() }
                case .confirm: ConfirmStep(model: model)
                case .preview: PreviewStep(model: model)
                case .done: DoneStep { dismiss() }
                }
            }
            .background(Palette.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") {
                        model.cancel()
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled(model.step != .text && model.step != .done)
    }
}

// MARK: Steps

private struct ConstraintsTextStep: View {
    @Bindable var model: PlanGenerationModel

    var body: some View {
        StepScroll {
            ScreenHeader(title: "本月限制")
            Text(model.rawText.isEmpty ? "用自己的話寫就好。" : "用自己的話寫就好。已帶入上次的內容。")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            if model.monthChoices.count > 1 {
                Picker("月份", selection: $model.month) {
                    ForEach(model.monthChoices, id: \.self) { month in
                        Text(month.monthKey == model.today.monthKey ? "本月（剩 \(model.today.days(to: model.today.lastOfMonth) + 1) 天）" : "\(month.month) 月").tag(month)
                    }
                }
                .pickerStyle(.segmented)
            }
            TextEditor(text: $model.rawText)
                .textRole(.body)
                .scrollContentBackground(.hidden)
                .padding(12)
                .frame(minHeight: 200)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.cornerRadius).stroke(Palette.inputBorder, lineWidth: 1))
                .overlay(alignment: .topLeading) {
                    if model.rawText.isEmpty {
                        Text("例如：平日只有 30 分鐘，週末 60 分鐘，週三休息，不做跑步")
                            .textRole(.body)
                            .foregroundStyle(Palette.textSecondary)
                            .padding(20)
                            .allowsHitTesting(false)
                    }
                }
            VStack(alignment: .leading, spacing: 6) {
                Text("會傳給 OpenAI 的內容")
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Palette.text)
                Text("這段文字、你的經驗與目標、可用動作清單。不會傳體重、姓名或聯絡方式；請勿在文字裡寫身分資料。")
                    .textRole(.secondary)
                    .foregroundStyle(Palette.textSecondary)
            }
            .cardStyle()
            ErrorText(message: model.errorMessage)
        } bottom: {
            PrimaryButton("解析限制") { model.parse() }
                .disabled(model.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

private struct ConfirmStep: View {
    @Bindable var model: PlanGenerationModel

    var body: some View {
        StepScroll {
            Button("‹ 修改文字") { model.step = .text }
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
            ScreenHeader(title: "確認條件")
            if let parsed = model.parsed {
                summary(parsed)
                if parsed.needsAnswers { ambiguities(parsed) }
                if !parsed.unsupportedRequests.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("這些要求 App 做不到，會略過：").textRole(.secondary, weight: .semibold)
                        ForEach(parsed.unsupportedRequests, id: \.self) { Text("・\($0)").textRole(.secondary) }
                    }
                    .foregroundStyle(Palette.textSecondary)
                    .cardStyle()
                }
                if model.healthConcern { healthCard }
                cardioCard
            }
            ErrorText(message: model.errorMessage)
        } bottom: {
            if model.parsed?.needsAnswers == true {
                PrimaryButton("回答並重新解析") { model.answerAmbiguities() }
                    .disabled(model.answers.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty })
            } else {
                PrimaryButton("生成課表") { model.generate() }
                    .disabled(!model.canGenerate)
            }
        }
    }

    private func summary(_ parsed: ParsedConstraints) -> some View {
        let snapshot = PlanGeneration.snapshot(
            parsed, monthKey: model.month.monthKey, rawText: model.rawText, cardioMode: .none, cardioFrequency: nil,
            professionalRestrictions: "", fallbackGoals: model.profile?.goals ?? []
        )
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        return VStack(spacing: 0) {
            row("每日時間", PlanScreen.limitsText(snapshot))
            row("固定休息", snapshot.requiredRestDays.isEmpty ? "沒有" : snapshot.requiredRestDays.map { "週\(names[$0 - 1])" }.joined(separator: "、"))
            row("目標", snapshot.goals.isEmpty ? "未指定" : snapshot.goals.map(\.title).joined(separator: "、"))
            row("地點", model.defaultGym?.name ?? "未設定")
            row("經驗", (model.profile?.experience ?? .beginner).title + (model.profile == nil ? "（預設，可在設定修改）" : ""))
            if !snapshot.excludedExerciseIDs.isEmpty || !snapshot.excludedEquipmentIDs.isEmpty || !snapshot.excludedTags.isEmpty {
                row("排除", ((snapshot.excludedExerciseIDs + snapshot.excludedEquipmentIDs).map(model.displayName) + snapshot.excludedTags.map(\.title)).joined(separator: "、"))
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).textRole(.body).foregroundStyle(Palette.text)
            Spacer(minLength: 12)
            Text(value).textRole(.secondary).foregroundStyle(Palette.textSecondary).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
    }

    private func ambiguities(_ parsed: ParsedConstraints) -> some View {
        ForEach(Array(parsed.ambiguities.enumerated()), id: \.offset) { index, ambiguity in
            VStack(alignment: .leading, spacing: 10) {
                Text(ambiguity.question).textRole(.body).foregroundStyle(Palette.text)
                FlowLayout(spacing: 8) {
                    ForEach(ambiguity.options, id: \.self) { option in
                        Chip(title: option, selected: model.answers[safe: index] == option) { model.answers[index] = option }
                    }
                }
                TextField("或自己寫", text: Binding(
                    get: { model.answers[safe: index] ?? "" },
                    set: { model.answers[index] = $0 }
                ))
                .textRole(.secondary)
            }
            .cardStyle()
        }
    }

    private var healthCard: some View {
        let fromText = model.parsed?.healthConcernDetected == true
        return VStack(alignment: .leading, spacing: 8) {
            Text(fromText ? "AI 判斷你的文字提到身體狀況" : "個人資料勾了「有健康疑慮」")
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.text)
            Text("App 不判斷傷病能承受的負荷。請填寫醫師或物理治療師允許的活動與強度；沒有的話不會生成課表。")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            TextField("專業人員給的限制", text: $model.professionalRestrictions, axis: .vertical)
                .textRole(.body)
                .padding(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.inputBorder, lineWidth: 1))
            if fromText {
                Button("沒有傷病，只是一般描述（重新判斷）") { model.dismissHealthConcern() }
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Palette.primary)
                    .frame(minHeight: Metrics.minTapSize)
            } else {
                Text("若已沒有健康疑慮，請到「設定 → 個人資料」關閉。")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .cardStyle()
    }

    private var cardioCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("這個月要排有氧嗎？").textRole(.section).foregroundStyle(Palette.text)
            FlowLayout(spacing: 8) {
                Chip(title: "一定要排", selected: model.cardioMode == .required) { model.cardioMode = .required }
                Chip(title: "有時間再排", selected: model.cardioMode == .optional) { model.cardioMode = .optional }
                Chip(title: "不排", selected: model.cardioMode == CardioMode.none) { model.cardioMode = CardioMode.none }
            }
            if let mode = model.cardioMode, mode != .none {
                Text("多常？").textRole(.secondary).foregroundStyle(Palette.textSecondary)
                FlowLayout(spacing: 8) {
                    Chip(title: "每個訓練日", selected: model.cardioFrequency == .every) { model.cardioFrequency = .every }
                    Chip(title: "每週 2 天", selected: model.cardioFrequency == .twice) { model.cardioFrequency = .twice }
                }
            }
        }
        .cardStyle()
    }
}

private struct PreviewStep: View {
    @Bindable var model: PlanGenerationModel
    @Environment(\.modelContext) private var context
    @Query private var exercises: [Exercise]
    @State private var expanded: Int?

    var body: some View {
        StepScroll {
            Button("‹ 返回") { model.step = .confirm }
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
            ScreenHeader(title: "課表預覽")
            Text("\(model.effectiveFrom.month)/\(model.effectiveFrom.day) 起至月底・每週循環")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            if let template = model.template, let snapshot = model.snapshot {
                VStack(spacing: 0) {
                    ForEach(template.days.sorted { $0.weekday < $1.weekday }, id: \.weekday) { day in
                        dayRow(day, snapshot: snapshot)
                        Divider().overlay(Palette.divider)
                    }
                }
                .padding(.horizontal, Metrics.cardPadding)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
                if !template.summary.isEmpty {
                    Text(template.summary).textRole(.secondary).foregroundStyle(Palette.textSecondary)
                }
            }
            Text("AI 依你的條件排出的課表，已通過本機規則檢查；不是醫療或專業訓練處方。")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
            ErrorText(message: model.errorMessage)
        } bottom: {
            PrimaryButton("確認啟用") { model.activate() }
            Button("重新生成") { model.generate() }
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
                .frame(minHeight: Metrics.minTapSize)
        }
    }

    private var lookup: [String: Exercise] {
        Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func dayRow(_ day: WeeklyTemplate.Day, snapshot: ConstraintsSnapshot) -> some View {
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        let planned = day.items.enumerated().map { $1.planned(order: $0) }
        let seconds = WorkoutTimeEstimator.seconds(for: planned) { lookup[$0]?.isPerSide ?? false } ?? 0
        let hasMainCardio = day.items.contains { $0.role == .main && lookup[$0.exerciseID]?.category == .cardio }
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                expanded = expanded == day.weekday ? nil : day.weekday
            } label: {
                HStack {
                    Text("週\(names[day.weekday - 1])").textRole(.body).frame(width: 44, alignment: .leading)
                    Text(day.dayType == .rest ? "休息" : day.title).textRole(.body)
                    Spacer()
                    Text(day.dayType == .rest ? "—" : "約 \(Int((Double(seconds) / 60).rounded())) 分")
                        .textRole(.secondary)
                        .foregroundStyle(Palette.textSecondary)
                    if day.dayType == .training {
                        Image(systemName: expanded == day.weekday ? "chevron.up" : "chevron.down").foregroundStyle(Palette.textSecondary)
                    }
                }
                .foregroundStyle(Palette.text)
                .frame(minHeight: Metrics.minTapSize)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(day.dayType == .rest)
            if day.dayType == .training, snapshot.cardioMode == .optional, !hasMainCardio {
                Text("這天沒有排主項有氧").textRole(.caption).foregroundStyle(Palette.textSecondary)
            }
            if expanded == day.weekday {
                ForEach(Array(day.items.enumerated()), id: \.offset) { _, item in
                    itemRow(item)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func itemRow(_ item: WeeklyTemplate.Item) -> some View {
        let exercise = lookup[item.exerciseID]
        let alternatives = (model.alternatives[item.exerciseID] ?? []).compactMap { lookup[$0]?.nameZh }
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("\(item.role.title)・\(exercise?.nameZh ?? item.exerciseID)").textRole(.secondary).foregroundStyle(Palette.text)
                Spacer()
                Text(PlanText.detail(trackingMode: item.trackingMode, sets: item.sets, reps: item.reps, durationSeconds: item.durationSeconds)
                     + (item.intensity.map { "・\($0.title)" } ?? ""))
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            if item.role == .main {
                Text(alternatives.isEmpty ? "無備用" : "備用：\(alternatives.joined(separator: "、"))")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .padding(.leading, 44)
    }
}

private struct WorkingStep: View {
    let message: String
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text(message).textRole(.body).foregroundStyle(Palette.text)
            Text("通常要十幾秒到一分鐘。").textRole(.secondary).foregroundStyle(Palette.textSecondary)
            SecondaryButton("取消", action: onCancel).frame(maxWidth: 200)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DoneStep: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            EmptyStateView(systemImage: "checkmark.circle", title: "已啟用新課表", message: "今日與計畫頁會顯示新的課表；過去的紀錄不受影響。")
            PrimaryButton("完成", action: onClose)
        }
        .padding(Metrics.screenPadding)
        .frame(maxHeight: .infinity)
    }
}

// MARK: Layout

/// A scrolling step with its main buttons pinned to the bottom.
private struct StepScroll<Content: View, Bottom: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let bottom: Bottom

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) { bottom }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, 8)
                .background(Palette.background)
        }
    }
}

private struct ErrorText: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .textRole(.secondary)
                .foregroundStyle(Palette.danger)
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
