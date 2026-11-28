import SwiftData
import SwiftUI

/// First launch (SPEC §3): safety notice → goals, experience, training days and time → the usual location.
/// The OpenAI key is left for Settings.
struct OnboardingFlow: View {
    let onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @Query private var equipment: [Equipment]

    @State private var step = 1
    @State private var draft = OnboardingDraft()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(title).textRole(.title).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("步驟 \(step) / 3").textRole(.secondary).foregroundStyle(Palette.textSecondary)
                    }
                    switch step {
                    case 1: SafetyNotice()
                    case 2: profileStep
                    default: locationStep
                    }
                    if let errorMessage {
                        Text(errorMessage).textRole(.secondary).foregroundStyle(Palette.danger)
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    PrimaryButton(buttonTitle, action: next)
                        .disabled(step == 2 && !draft.isValid)
                    if step > 1 {
                        Button("上一步") { step -= 1 }
                            .textRole(.body, weight: .semibold)
                            .foregroundStyle(Palette.primary)
                            .frame(minHeight: Metrics.minTapSize)
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, 8)
                .background(Palette.background)
            }
        }
        .onAppear {
            draft = OnboardingDraft(profile: profiles.first, gym: try? context.fetch(FetchDescriptor<GymProfile>()).first(where: \.isDefault))
            if draft.equipmentIDs.isEmpty {
                draft.equipmentIDs = Set(GymTemplate.fullGym.equipmentIDs(allEquipment: equipment.map(\.id)))
            }
        }
    }

    private var title: String {
        switch step {
        case 1: "開始之前"
        case 2: "你的目標"
        default: "訓練地點"
        }
    }

    private var buttonTitle: String {
        switch step {
        case 1: "我了解"
        case 2: "下一步：訓練地點"
        default: "完成"
        }
    }

    private func next() {
        guard step == 3 else {
            step += 1
            return
        }
        do {
            try OnboardingStore.save(draft, in: context, now: .now)
            onFinish()
        } catch {
            errorMessage = "儲存失敗：\(error.localizedDescription)"
        }
    }

    // MARK: Step 2 (docs/ui/06)

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            FlowLayout(spacing: 10) {
                ForEach(Goal.allCases, id: \.self) { goal in
                    Chip(title: goal.title, selected: draft.goals.contains(goal)) {
                        if draft.goals.contains(goal) { draft.goals.remove(goal) } else { draft.goals.insert(goal) }
                    }
                }
            }
            section("訓練經驗") {
                FlowLayout(spacing: 10) {
                    ForEach(Experience.allCases, id: \.self) { level in
                        Chip(title: level.title, selected: draft.experience == level) { draft.experience = level }
                    }
                }
            }
            section("可訓練日") {
                // One row, as asked in SPEC §4.
                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { day in
                        WeekdayToggle(day: day, selected: draft.weekdays.contains(day)) {
                            if draft.weekdays.contains(day) { draft.weekdays.remove(day) } else { draft.weekdays.insert(day) }
                        }
                    }
                }
            }
            section("每天大約可以練") {
                Stepper(value: $draft.minutes, in: 10...180, step: 5) {
                    Text("\(draft.minutes) 分鐘").textRole(.body).foregroundStyle(Palette.text)
                }
            }
            section("身體資料（選填）") {
                HStack(spacing: 12) {
                    numberField("身高 cm", text: $draft.heightText)
                    numberField("體重 kg", text: $draft.weightText)
                }
                Text("體重只用來在手機上估算熱量，不會傳給 AI。")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("我有需要注意的健康狀況或傷勢", isOn: $draft.hasHealthConcern)
                    .toggleStyle(CheckboxToggleStyle())
                    .frame(minHeight: Metrics.minTapSize)
                if draft.hasHealthConcern {
                    TextField("醫師或物理治療師允許的活動與強度", text: $draft.clearanceNote, axis: .vertical)
                        .textRole(.body)
                        .padding(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.inputBorder, lineWidth: 1))
                    Text("沒有專業人員給的限制時，App 不會生成課表（SPEC §8.7）。")
                        .textRole(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .cardStyle()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).textRole(.section).foregroundStyle(Palette.text)
            content()
        }
    }

    private func numberField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).textRole(.secondary).foregroundStyle(Palette.textSecondary)
            TextField("", text: text)
                .keyboardType(.decimalPad)
                .textRole(.body)
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.inputBorder, lineWidth: 1))
                .accessibilityLabel(title)
        }
    }

    // MARK: Step 3 (docs/ui/05)

    private var locationStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("地點名稱", text: $draft.gymName)
                .textRole(.body)
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.inputBorder, lineWidth: 1))
                .accessibilityLabel("地點名稱")
            EquipmentPicker(equipment: equipment, selection: $draft.equipmentIDs)
            Text("之後可以在「設定 → 訓練地點與器材」新增其他地點。OpenAI API key 也可以之後再到設定貼上。")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
    }
}

/// A round weekday button; seven fit on one row.
private struct WeekdayToggle: View {
    let day: Int
    let selected: Bool
    let action: () -> Void

    private static let names = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        Button(action: action) {
            Text(Self.names[day - 1])
                .textRole(.body)
                .foregroundStyle(selected ? Palette.onPrimary : Palette.text)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapSize)
                .aspectRatio(1, contentMode: .fit)
                .background(selected ? Palette.primary : Palette.card, in: Circle())
                .overlay(Circle().stroke(selected ? Color.clear : Palette.inputBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("星期\(Self.names[day - 1])")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// SPEC §11, shown first at launch and again from Settings.
struct SafetyNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            point("figure.strengthtraining.traditional", "Kitaeka 是一般的健身規劃工具，不做診斷，也不提供復健或醫療處方。")
            point("heart.text.square", "運動中出現胸痛、暈眩、異常呼吸困難等狀況，請立刻停止並就醫。")
            point("stethoscope", "初次健身又有健康疑慮時，請先確認醫師或物理治療師允許的活動與強度。")
            point("flame", "熱量是依公式估算的數字，不等同手錶或儀器量測。")
            point("lock.shield", "生成課表時會把你的目標、限制與可用動作傳給 OpenAI；不傳姓名、聯絡方式或體重。所有紀錄只存在這支手機。")
        }
        .cardStyle()
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Palette.primary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text).textRole(.body).foregroundStyle(Palette.text)
        }
    }
}

/// What onboarding collects, filled from existing data when it is run again.
struct OnboardingDraft: Equatable {
    var goals: Set<Goal> = []
    var experience: Experience = .beginner
    var weekdays: Set<ISOWeekday> = []
    var minutes = 30
    var heightText = ""
    var weightText = ""
    var hasHealthConcern = false
    var clearanceNote = ""
    var gymName = "我的健身房"
    var equipmentIDs: Set<String> = []

    var isValid: Bool { !weekdays.isEmpty }

    init() {}

    init(profile: UserProfile?, gym: GymProfile?) {
        if let profile {
            goals = Set(profile.goals)
            experience = profile.experience
            weekdays = Set(profile.preferredWeekdays)
            minutes = profile.defaultMinutes
            heightText = profile.heightCm.map(ProfileSection.format) ?? ""
            weightText = profile.weightKg.map(ProfileSection.format) ?? ""
            hasHealthConcern = profile.hasHealthConcern
            clearanceNote = profile.professionalClearanceNote ?? ""
        }
        if let gym {
            gymName = gym.name
            equipmentIDs = Set(gym.availableEquipmentIDs)
        }
    }
}

@MainActor
enum OnboardingStore {
    static let completedKey = "onboardingCompleted"

    /// Creates or updates the profile and the default location in one save.
    static func save(_ draft: OnboardingDraft, in context: ModelContext, now: Date, defaults: UserDefaults = .standard) throws {
        let profile = try context.fetch(FetchDescriptor<UserProfile>()).first ?? {
            let created = UserProfile(goals: [], experience: .beginner, preferredWeekdays: [], defaultMinutes: 30, updatedAt: now)
            context.insert(created)
            return created
        }()
        profile.goals = Goal.allCases.filter(draft.goals.contains)
        profile.experience = draft.experience
        profile.preferredWeekdays = draft.weekdays.sorted()
        profile.defaultMinutes = draft.minutes
        profile.heightCm = ProfileSection.number(draft.heightText)
        profile.weightKg = ProfileSection.number(draft.weightText)
        profile.hasHealthConcern = draft.hasHealthConcern
        let note = draft.clearanceNote.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.professionalClearanceNote = draft.hasHealthConcern && !note.isEmpty ? note : nil
        profile.updatedAt = now

        let name = draft.gymName.trimmingCharacters(in: .whitespacesAndNewlines)
        let equipment = draft.equipmentIDs.union([Equipment.bodyweightID]).sorted()
        let gyms = try context.fetch(FetchDescriptor<GymProfile>())
        if let gym = gyms.first(where: \.isDefault) ?? gyms.first {
            gym.name = name.isEmpty ? gym.name : name
            gym.availableEquipmentIDs = equipment
            gym.isDefault = true
        } else {
            context.insert(GymProfile(name: name.isEmpty ? "我的健身房" : name, availableEquipmentIDs: equipment, isDefault: true, createdAt: now))
        }
        try context.save()
        defaults.set(true, forKey: completedKey)
    }
}
