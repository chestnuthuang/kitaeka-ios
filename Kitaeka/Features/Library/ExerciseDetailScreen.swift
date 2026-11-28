import SwiftData
import SwiftUI

/// An exercise's details and its review (SPEC §5.4, §7 檢核門檻). Changing anything on a reviewed exercise sends
/// it back to「未檢核」, so a reviewed exercise is always the version that was checked.
struct ExerciseDetailScreen: View {
    @Bindable var exercise: Exercise

    @Environment(\.modelContext) private var context
    @Query private var equipment: [Equipment]

    @State private var confirmation = ExerciseReview.Confirmation()
    @State private var editingText = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            basicsSection
            textSection
            tagsSection
            sourceSection
            videoSection
            metSection
            reviewSection
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .navigationTitle(exercise.nameZh)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editingText) {
            TextEditSheet(instructions: exercise.instructions, cautions: exercise.cautions) { steps, cautions in
                edit {
                    exercise.instructions = steps
                    exercise.cautions = cautions
                }
            }
            .appAppearance()
        }
        .onAppear {
            // A reviewed exercise was confirmed already.
            if exercise.reviewStatus == .reviewed { confirmation = .init(basics: true, text: true) }
        }
    }

    // MARK: Sections

    private var basicsSection: some View {
        Section {
            LabeledContent("中文", value: exercise.nameZh)
            LabeledContent("英文", value: exercise.nameEn)
            LabeledContent("類別", value: exercise.category.title)
            LabeledContent("器材", value: exercise.equipmentIDs.map { equipmentName($0) }.joined(separator: "＋"))
            LabeledContent("主要肌群", value: exercise.primaryMuscles.map(\.title).joined(separator: "、"))
            if !exercise.secondaryMuscles.isEmpty {
                LabeledContent("次要肌群", value: exercise.secondaryMuscles.map(\.title).joined(separator: "、"))
            }
            LabeledContent("動作模式", value: exercise.movementPattern.title)
            LabeledContent("難度", value: exercise.difficulty.title)
            LabeledContent("記錄方式", value: exercise.trackingMode == .reps ? "次數" : "時間")
            if exercise.isPerSide { LabeledContent("單側", value: "次數與秒數指單側") }
            LabeledContent("可用於", value: exercise.allowedRoles.map(\.title).joined(separator: "、"))
            ExerciseImagesView(images: exercise.images)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        } header: {
            HStack {
                Text("基本資料")
                Spacer()
                Text(exercise.reviewStatus.title)
            }
        } footer: {
            Text("這幾項有錯時，請按最下方「不採用」，再告訴我要怎麼改。")
        }
    }

    private var textSection: some View {
        Section {
            ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { number, step in
                Text("\(number + 1). \(step)")
            }
            ForEach(exercise.cautions, id: \.self) { caution in
                Label(caution, systemImage: "exclamationmark.triangle")
            }
            Button("編輯步驟與注意事項") { editingText = true }
        } header: {
            Text("步驟與注意事項")
        }
    }

    private var tagsSection: some View {
        Section {
            ForEach(RestrictionTag.allCases, id: \.self) { tag in
                Toggle(tag.title, isOn: Binding(
                    get: { exercise.restrictionTags.contains(tag) },
                    set: { on in
                        edit {
                            if on { exercise.restrictionTags.append(tag) } else { exercise.restrictionTags.removeAll { $0 == tag } }
                            exercise.restrictionTags.sort { RestrictionTag.allCases.firstIndex(of: $0)! < RestrictionTag.allCases.firstIndex(of: $1)! }
                        }
                    }
                ))
            }
            Toggle("以上已逐一判斷", isOn: Binding(
                get: { exercise.tagsReviewed },
                set: { on in edit { exercise.tagsReviewed = on } }
            ))
            .bold()
        } header: {
            Text("限制標籤")
        } footer: {
            Text("勾起來代表這個動作有這項負荷或需求；沒勾代表確認沒有。月限制排除某個標籤時，標籤還沒判斷完的動作一律不會排入。")
        }
    }

    private var sourceSection: some View {
        Section {
            TextField("來源（網址，或「自行撰寫」）", text: textBinding(\.sourceURL))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("授權（例如 CC BY-SA 4.0、自有）", text: textBinding(\.license))
                .textInputAutocapitalization(.never)
        } header: {
            Text("來源與授權")
        } footer: {
            Text("目前的步驟是 Claude 依一般做法寫的草稿，不是從資料庫匯入；你確認或改寫後，可填「自行撰寫」與「自有」。")
        }
    }

    private var videoSection: some View {
        Section {
            TextField("教學影片網址（https）", text: Binding(
                get: { exercise.videoURL ?? "" },
                set: { text in
                    edit {
                        let trimmed = text.trimmingCharacters(in: .whitespaces)
                        exercise.videoURL = trimmed.isEmpty ? nil : trimmed
                        exercise.videoCheckedAt = nil
                    }
                }
            ))
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if let text = exercise.videoURL {
                if ExerciseReview.isValidVideoURL(text), let url = URL(string: text) {
                    Link("開啟影片", destination: url)
                    Toggle("已看過，內容正確且連結有效", isOn: Binding(
                        get: { exercise.videoCheckedAt != nil },
                        set: { on in edit { exercise.videoCheckedAt = on ? .now : nil } }
                    ))
                } else {
                    Text("請輸入 https 開頭的網址").foregroundStyle(Palette.danger)
                }
            } else if let search = ExerciseReview.youTubeSearchURL(for: exercise.record) {
                Link("在 YouTube 搜尋（未經驗證）", destination: search)
            }
        } header: {
            Text("影片")
        } footer: {
            Text("沒有影片也可以檢核；有填就必須實際看過。App 只放連結，不下載影片。")
        }
    }

    @ViewBuilder private var metSection: some View {
        Section {
            if let met = exercise.metByIntensity {
                ForEach(Intensity.allCases, id: \.self) { intensity in
                    LabeledContent(intensity.title, value: met[intensity].map { "\($0.value.formatted())（\($0.sourceCode)）" } ?? "無法估算")
                }
            } else if let value = exercise.metValue {
                LabeledContent("整場活動", value: "\(value.formatted())（\(exercise.metSourceCode ?? "—")）")
            } else {
                Text("沒有 MET，熱量顯示「無法估算」").foregroundStyle(Palette.textSecondary)
            }
        } header: {
            Text("MET（2024 Adult Compendium）")
        } footer: {
            Text("檢核不包含 MET；數值依 SPEC 填入，不能自行修改。")
        }
    }

    private var reviewSection: some View {
        let record = exercise.record
        return Section {
            Toggle(ExerciseReview.Check.basics.title, isOn: $confirmation.basics)
            Toggle(ExerciseReview.Check.text.title, isOn: $confirmation.text)
            // Each check can be completed here, without hunting for the matching section above.
            Toggle(isOn: Binding(
                get: { exercise.tagsReviewed },
                set: { on in edit { exercise.tagsReviewed = on } }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ExerciseReview.Check.tags.title)
                    Text(exercise.restrictionTags.isEmpty ? "目前沒有勾任何標籤；要改請到上方「限制標籤」" : "目前勾選：\(exercise.restrictionTags.map(\.title).joined(separator: "、"))；要改請到上方「限制標籤」")
                        .textRole(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            checkRow(.source, record)
            if !ExerciseReview.isSatisfied(.source, record, confirmation: confirmation) {
                Button("內容由我確認：填入「自行撰寫」「自有」") {
                    edit {
                        if (exercise.sourceURL ?? "").trimmingCharacters(in: .whitespaces).isEmpty { exercise.sourceURL = "自行撰寫" }
                        if (exercise.license ?? "").trimmingCharacters(in: .whitespaces).isEmpty { exercise.license = "自有" }
                    }
                }
            }
            checkRow(.video, record)
            if exercise.reviewStatus == .reviewed {
                LabeledContent("已檢核", value: exercise.reviewedAt?.formatted(date: .abbreviated, time: .omitted) ?? "")
                Button("改回未檢核") { setStatus(.unverified) }
            } else {
                Button("標記為已檢核") { setStatus(.reviewed) }
                    .disabled(!ExerciseReview.canMarkReviewed(record, confirmation: confirmation))
            }
            if exercise.reviewStatus != .rejected {
                Button("不採用", role: .destructive) { setStatus(.rejected) }
            } else {
                Button("改回未檢核") { setStatus(.unverified) }
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(Palette.danger) }
        } header: {
            Text("檢核")
        } footer: {
            Text("只有「已檢核」的動作會進入 AI 課表。這是自用的檢核，不等同專業安全認證。")
        }
    }

    private func checkRow(_ check: ExerciseReview.Check, _ record: ExerciseRecord) -> some View {
        let satisfied = ExerciseReview.isSatisfied(check, record, confirmation: confirmation)
        return Label(check.title, systemImage: satisfied ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(satisfied ? Palette.primary : Palette.textSecondary)
    }

    // MARK: Helpers

    private func equipmentName(_ id: String) -> String {
        equipment.first { $0.id == id }?.nameZh ?? id
    }

    private func textBinding(_ keyPath: ReferenceWritableKeyPath<Exercise, String?>) -> Binding<String> {
        Binding(
            get: { exercise[keyPath: keyPath] ?? "" },
            set: { text in
                edit {
                    let trimmed = text.trimmingCharacters(in: .whitespaces)
                    exercise[keyPath: keyPath] = trimmed.isEmpty ? nil : text
                }
            }
        )
    }

    /// Any change keeps the user's content from seed updates and needs a new review.
    private func edit(_ change: () -> Void) {
        change()
        exercise.userEdited = true
        if exercise.reviewStatus == .reviewed {
            exercise.reviewStatus = .unverified
            exercise.reviewedAt = nil
        }
        save()
    }

    private func setStatus(_ status: ReviewStatus) {
        exercise.reviewStatus = status
        exercise.reviewedAt = status == .unverified ? nil : .now
        save()
    }

    private func save() {
        do {
            try context.save()
            errorMessage = nil
        } catch {
            errorMessage = "儲存失敗：\(error.localizedDescription)"
        }
    }
}

/// One step or caution per line.
private struct TextEditSheet: View {
    let onSave: ([String], [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var steps: String
    @State private var cautions: String

    init(instructions: [String], cautions: [String], onSave: @escaping ([String], [String]) -> Void) {
        self.onSave = onSave
        _steps = State(initialValue: instructions.joined(separator: "\n"))
        _cautions = State(initialValue: cautions.joined(separator: "\n"))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("步驟（一行一步）") {
                    TextEditor(text: $steps).frame(minHeight: 180)
                }
                Section("注意事項（一行一項）") {
                    TextEditor(text: $cautions).frame(minHeight: 120)
                }
            }
            .navigationTitle("編輯")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        onSave(lines(steps), lines(cautions))
                        dismiss()
                    }
                }
            }
        }
    }

    private func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
