import SwiftUI

/// 「沒有這台器材／被占用」during a workout (SPEC §8.9 訓練中, docs/ui/03). Busy equipment swaps for this session
/// only; ticking「這裡沒有這台」also removes the equipment from the location.
struct SwapSheet: View {
    let item: SessionItemSnapshot
    let options: [ExerciseRecord]
    let equipmentNames: [String: String]
    /// The current exercise's equipment, which「這裡沒有這台」would remove. Empty for bodyweight.
    let removableEquipment: [String]
    let onChoose: (ExerciseRecord?, _ removeFromLocation: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var removeFromLocation = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("替換「\(item.nameZh)」，只影響這次訓練。")
                        .textRole(.body)
                        .foregroundStyle(Palette.textSecondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("備用動作")
                            .textRole(.section)
                            .foregroundStyle(Palette.text)
                            .padding(.vertical, 12)
                        if options.isEmpty {
                            Text("這裡沒有符合條件的備用動作。可以略過這個動作。")
                                .textRole(.secondary)
                                .foregroundStyle(Palette.textSecondary)
                                .padding(.bottom, 12)
                        }
                        ForEach(options, id: \.id) { option in
                            Button {
                                choose(option)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option.nameZh).textRole(.body).foregroundStyle(Palette.text)
                                        Text(option.equipmentIDs.map { equipmentNames[$0] ?? $0 }.joined(separator: "＋"))
                                            .textRole(.secondary)
                                            .foregroundStyle(Palette.textSecondary)
                                    }
                                    Spacer()
                                    Text("選擇").textRole(.body).foregroundStyle(Palette.primary)
                                }
                                .frame(minHeight: Metrics.minTapSize)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider().overlay(Palette.divider)
                        }
                        if !kindsMissing.isEmpty {
                            Text(kindsMissing)
                                .textRole(.secondary)
                                .foregroundStyle(Palette.textSecondary)
                                .padding(.vertical, 10)
                        }
                        if !removableEquipment.isEmpty {
                            Toggle(isOn: $removeFromLocation) {
                                Text("這裡沒有\(removableEquipment.map { equipmentNames[$0] ?? $0 }.joined(separator: "＋"))（從地點移除）")
                                    .textRole(.body)
                                    .foregroundStyle(Palette.text)
                            }
                            .toggleStyle(CheckboxToggleStyle())
                            .frame(minHeight: Metrics.minTapSize)
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(.horizontal, Metrics.cardPadding)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 12)
            }
            .background(Palette.background)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    SecondaryButton("略過這個動作") { choose(nil) }
                    SecondaryButton("取消") { dismiss() }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, 8)
                .background(Palette.background)
            }
            .navigationTitle("沒有這台器材／被占用")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// e.g.「沒有徒手替代版本」, so an empty kind is visible rather than silently missing (docs/ui/03).
    private var kindsMissing: String {
        guard item.trackingMode == .reps || item.intensity == nil else { return "" }
        let kinds = Set(options.map(AlternativeFinder.Kind.of))
        return kinds.contains(.bodyweight) ? "" : "沒有徒手替代版本"
    }

    private func choose(_ option: ExerciseRecord?) {
        onChoose(option, removeFromLocation)
        dismiss()
    }
}

/// Builds the missing-equipment list for a set of session items.
enum MissingEquipmentCheck {
    static func filter(for plan: WorkoutPlan?) -> ExerciseFilter {
        // Demo plans use the unreviewed demo seed; real plans only reviewed exercises.
        ExerciseFilter(constraints: plan?.constraintsSnapshot, requireReviewed: !(plan?.isDemo ?? true))
    }

    static func entries(
        _ items: [SessionItemSnapshot],
        stored: [UUID: [String]],
        exercises: [ExerciseRecord],
        filter: ExerciseFilter,
        location: TrainingLocation,
        loggedItemIDs: Set<UUID>
    ) -> [MissingEquipmentSheet.Entry] {
        let byID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let equipment = location.equipment
        return SessionAdjustment.missing(items, exercises: byID, equipment: equipment, loggedItemIDs: loggedItemIDs).compactMap { item in
            guard let original = byID[item.performedExerciseID] else { return nil }
            return MissingEquipmentSheet.Entry(
                item: item,
                missingEquipment: AlternativeFinder.missingEquipment(original, equipment: equipment),
                options: AlternativeFinder.suggestions(
                    for: original, role: item.role, stored: stored[item.plannedItemID] ?? [],
                    in: exercises, filter: filter, equipment: equipment
                )
            )
        }
    }

    /// Warning text when the adjusted items no longer fit the day's time limit.
    static func overTime(
        _ items: [SessionItemSnapshot],
        swaps: [UUID: ExerciseRecord],
        skips: Set<UUID>,
        exercises: [ExerciseRecord],
        budgetSeconds: Int,
        defaults: TrainingPolicy.SwapDefaults
    ) -> String? {
        guard budgetSeconds > 0 else { return nil }
        let adjusted = items.map { item in
            if let record = swaps[item.plannedItemID] { return SessionAdjustment.swap(item, to: record, defaults: defaults) }
            var item = item
            if skips.contains(item.plannedItemID) { item.skipped = true }
            return item
        }
        let byID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let seconds = SessionAdjustment.estimatedSeconds(adjusted, exercises: byID)
        guard seconds > budgetSeconds else { return nil }
        return "替換後約 \(Int((Double(seconds) / 60).rounded())) 分鐘，超過今天的 \(budgetSeconds / 60) 分鐘。時間不夠時可以略過部分動作。"
    }
}
