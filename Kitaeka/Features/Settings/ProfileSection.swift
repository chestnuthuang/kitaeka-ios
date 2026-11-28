import SwiftData
import SwiftUI

/// The parts of the profile the planner and calorie estimate need (SPEC §5.6). Weight stays on the phone; it is
/// never sent to the planner.
struct ProfileSection: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]

    @State private var weightText = ""
    @State private var heightText = ""

    private var profile: UserProfile? { profiles.first }

    var body: some View {
        Section {
            Picker("經驗", selection: binding(\.experience, default: .beginner)) {
                ForEach(Experience.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                Text("體重")
                TextField("選填", text: $weightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .onChange(of: weightText) { _, text in update { $0.weightKg = Self.number(text) } }
                Text("kg").foregroundStyle(Palette.textSecondary)
            }
            HStack {
                Text("身高")
                TextField("選填", text: $heightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .onChange(of: heightText) { _, text in update { $0.heightCm = Self.number(text) } }
                Text("cm").foregroundStyle(Palette.textSecondary)
            }
            Toggle("有健康疑慮（傷病、手術、醫囑等）", isOn: binding(\.hasHealthConcern, default: false))
            if profile?.hasHealthConcern == true {
                TextField("專業人員允許的活動與強度", text: Binding(
                    get: { profile?.professionalClearanceNote ?? "" },
                    set: { text in update { $0.professionalClearanceNote = text.isEmpty ? nil : text } }
                ), axis: .vertical)
            }
        } header: {
            Text("個人資料")
        } footer: {
            Text("經驗決定訓練量上限。體重只用來在手機上估算熱量，不會傳給 AI。有健康疑慮時，需填寫專業人員給的限制才能生成課表。")
        }
        .onAppear {
            weightText = profile?.weightKg.map(Self.format) ?? ""
            heightText = profile?.heightCm.map(Self.format) ?? ""
        }
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<UserProfile, Value>, default value: Value) -> Binding<Value> {
        Binding(
            get: { profile?[keyPath: keyPath] ?? value },
            set: { newValue in update { $0[keyPath: keyPath] = newValue } }
        )
    }

    /// Creates the profile on first use.
    private func update(_ change: (UserProfile) -> Void) {
        let target = profile ?? {
            let created = UserProfile(goals: [], experience: .beginner, preferredWeekdays: [], defaultMinutes: 30, updatedAt: .now)
            context.insert(created)
            return created
        }()
        change(target)
        target.updatedAt = .now
        try? context.save()
    }

    nonisolated static func number(_ text: String) -> Double? {
        let value = Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    nonisolated static func format(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
    }
}
