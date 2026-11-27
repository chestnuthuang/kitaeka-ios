import SwiftData
import SwiftUI

/// Picks where today's training happens: a saved location, or a one-off from a template that is not added to the
/// list (SPEC §8.10).
struct LocationPickerSheet: View {
    let current: TrainingLocation?
    let onSelect: (TrainingLocation) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \GymProfile.createdAt) private var gyms: [GymProfile]
    @Query private var equipment: [Equipment]

    var body: some View {
        NavigationStack {
            List {
                Section("常用地點") {
                    ForEach(gyms) { gym in
                        Button {
                            choose(GymStore.location(gym))
                        } label: {
                            row(gym.name, detail: gym.isDefault ? "預設" : nil, selected: current?.gymID == gym.id)
                        }
                    }
                    NavigationLink("管理地點") { GymListScreen() }
                }
                Section {
                    ForEach(GymTemplate.allCases) { template in
                        Button {
                            let ids = template.equipmentIDs(allEquipment: equipment.map(\.id))
                            choose(TrainingLocation(gymID: nil, name: "臨時：\(template.title)", equipmentIDs: ids))
                        } label: {
                            row(template.title, detail: nil, selected: current?.gymID == nil && current?.name == "臨時：\(template.title)")
                        }
                    }
                } header: {
                    Text("只用一次")
                } footer: {
                    Text("器材只記在這次訓練，不會加入地點清單。")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("今天地點")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func row(_ title: String, detail: String?, selected: Bool) -> some View {
        HStack {
            Text(title).foregroundStyle(Palette.text)
            if let detail {
                Text(detail)
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark").foregroundStyle(Palette.primary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choose(_ location: TrainingLocation) {
        onSelect(location)
        dismiss()
    }
}

/// Lists items this location cannot do with a suggested alternative each; applied in one go or changed one by one
/// (SPEC §8.9 開始訓練時, docs/ui/02). Only today's session changes.
struct MissingEquipmentSheet: View {
    struct Entry: Identifiable {
        var item: SessionItemSnapshot
        var missingEquipment: [String]
        var options: [ExerciseRecord]
        var id: UUID { item.plannedItemID }
    }

    let locationName: String
    let entries: [Entry]
    let equipmentNames: [String: String]
    let confirmTitle: String
    /// Warning when the chosen swaps push the day over its time limit; nil when it fits.
    let overTime: ([UUID: ExerciseRecord], Set<UUID>) -> String?
    let onApply: ([UUID: ExerciseRecord], Set<UUID>) -> Void
    let onCancel: () -> Void

    /// Chosen replacement per item; nil means skip it.
    @State private var choices: [UUID: String?] = [:]
    @State private var expanded: Set<UUID> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("「\(locationName)」缺少 \(entries.count) 個動作需要的器材。")
                        .textRole(.body)
                        .foregroundStyle(Palette.textSecondary)
                    ForEach(entries) { entry in card(entry) }
                    Text("只影響今天，原本的課表不變。")
                        .textRole(.secondary)
                        .foregroundStyle(Palette.textSecondary)
                    if let warning = overTime(swaps, skips) {
                        Label(warning, systemImage: "clock.badge.exclamationmark")
                            .textRole(.secondary)
                            .foregroundStyle(Palette.danger)
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 12)
            }
            .background(Palette.background)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    PrimaryButton(confirmTitle) { onApply(swaps, skips) }
                    Button("略過缺器材的動作") { onApply([:], Set(entries.map(\.id))) }
                        .textRole(.body, weight: .semibold)
                        .foregroundStyle(Palette.primary)
                        .frame(minHeight: Metrics.minTapSize)
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, 8)
                .background(Palette.background)
            }
            .navigationTitle("換個動作")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回", action: onCancel)
                }
            }
        }
        .onAppear {
            for entry in entries where choices[entry.id] == nil {
                choices[entry.id] = .some(entry.options.first?.id)
            }
        }
    }

    private var swaps: [UUID: ExerciseRecord] {
        var result: [UUID: ExerciseRecord] = [:]
        for entry in entries {
            if let chosen = choice(entry), let record = entry.options.first(where: { $0.id == chosen }) {
                result[entry.id] = record
            }
        }
        return result
    }

    private var skips: Set<UUID> {
        Set(entries.filter { choice($0) == nil }.map(\.id))
    }

    private func choice(_ entry: Entry) -> String? {
        choices[entry.id] ?? entry.options.first?.id
    }

    private func card(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("原動作")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
            Text("\(entry.item.nameZh) \(entry.item.nameEn)")
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.text)
            Text("缺：\(entry.missingEquipment.map { equipmentNames[$0] ?? $0 }.joined(separator: "、"))")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)

            if let chosen = choice(entry), let record = entry.options.first(where: { $0.id == chosen }) {
                Text("建議備用")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.top, 4)
                Text("\(record.nameZh) \(record.nameEn)")
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Palette.primary)
                Text(keepText(entry.item, swappedTo: record))
                    .textRole(.secondary)
                    .foregroundStyle(Palette.textSecondary)
            } else {
                Text(entry.options.isEmpty ? "這裡沒有可用的備用動作，這個動作會略過。" : "這個動作會略過。")
                    .textRole(.secondary)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.top, 4)
            }

            if !entry.options.isEmpty {
                Button(expanded.contains(entry.id) ? "收起" : "改選其他") {
                    if expanded.contains(entry.id) { expanded.remove(entry.id) } else { expanded.insert(entry.id) }
                }
                .textRole(.body, weight: .semibold)
                .foregroundStyle(Palette.primary)
                .frame(minHeight: Metrics.minTapSize)
                if expanded.contains(entry.id) {
                    ForEach(entry.options, id: \.id) { option in
                        optionRow("\(option.nameZh) \(option.nameEn)", selected: choice(entry) == option.id) {
                            choices[entry.id] = .some(option.id)
                        }
                    }
                    optionRow("略過這個動作", selected: choice(entry) == nil) {
                        choices[entry.id] = .some(nil)
                    }
                }
            }
        }
        .cardStyle()
    }

    private func optionRow(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Palette.primary : Palette.textSecondary)
                Text(title)
                    .textRole(.body)
                    .foregroundStyle(Palette.text)
                Spacer()
            }
            .frame(minHeight: Metrics.minTapSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func keepText(_ item: SessionItemSnapshot, swappedTo record: ExerciseRecord) -> String {
        if record.trackingMode != item.trackingMode { return "組數與休息保留，次數改用預設值・重量清空" }
        return item.trackingMode == .reps ? "保留 \(item.rowDetail)・重量清空" : "保留 \(item.rowDetail)"
    }
}
