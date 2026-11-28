import SwiftData
import SwiftUI

/// Training locations and their equipment (SPEC §5.4, docs/ui/05).
struct GymListScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GymProfile.createdAt) private var gyms: [GymProfile]
    @Query private var equipment: [Equipment]

    @State private var selectedID: UUID?
    @State private var draftName = ""
    @State private var draftEquipment: Set<String> = []
    @State private var choosingTemplate = false
    @State private var confirmingDelete = false
    @State private var notice: String?
    @State private var errorMessage: String?

    private var selected: GymProfile? {
        gyms.first { $0.id == selectedID } ?? gyms.first(where: \.isDefault) ?? gyms.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                chips
                if let gym = selected {
                    editor(gym)
                } else {
                    EmptyStateView(systemImage: "mappin.and.ellipse", title: "還沒有地點", message: "按「新增」從範本建立第一個地點。")
                }
                if let errorMessage {
                    Text(errorMessage).textRole(.secondary).foregroundStyle(Palette.danger)
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.vertical, 12)
        }
        .background(Palette.background)
        .safeAreaInset(edge: .bottom) {
            if let gym = selected {
                VStack(spacing: 4) {
                    PrimaryButton("儲存") { save(gym) }
                    if !gym.isDefault {
                        Button("設為預設地點") { perform { try GymStore.setDefault(gym, in: context) } }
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
        .navigationTitle("訓練地點")
        .onAppear { load(selected) }
        .onChange(of: selectedID) { _, _ in load(selected) }
        .confirmationDialog("從範本新增地點", isPresented: $choosingTemplate, titleVisibility: .visible) {
            ForEach(GymTemplate.allCases) { template in
                Button(template.title) { add(template) }
            }
        }
        .confirmationDialog("刪除「\(selected?.name ?? "")」？", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("刪除", role: .destructive) {
                guard let gym = selected else { return }
                perform { try GymStore.delete(gym, in: context) }
                selectedID = nil
            }
        } message: {
            Text("過去的訓練紀錄不受影響。")
        }
        .alert("已儲存", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("好") {}
        } message: {
            Text(notice ?? "")
        }
    }

    private var chips: some View {
        FlowLayout(spacing: 10) {
            ForEach(gyms) { gym in
                Chip(title: gym.isDefault ? "\(gym.name)・預設" : gym.name, selected: gym.id == selected?.id) {
                    selectedID = gym.id
                }
            }
            Chip(title: "＋ 新增", selected: false) { choosingTemplate = true }
        }
    }

    private func editor(_ gym: GymProfile) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("地點名稱", text: $draftName)
                .textRole(.body)
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.inputBorder, lineWidth: 1))
                .accessibilityLabel("地點名稱")

            EquipmentPicker(equipment: equipment, selection: $draftEquipment)

            if gyms.count > 1 {
                Button("刪除這個地點", role: .destructive) { confirmingDelete = true }
                    .textRole(.body)
                    .foregroundStyle(Palette.danger)
                    .frame(minHeight: Metrics.minTapSize)
            }
        }
    }

    private func load(_ gym: GymProfile?) {
        guard let gym else { return }
        draftName = gym.name
        draftEquipment = Set(gym.availableEquipmentIDs).union([Equipment.bodyweightID])
    }

    private func add(_ template: GymTemplate) {
        perform {
            let gym = try GymStore.create(from: template, in: context, now: .now)
            selectedID = gym.id
        }
    }

    private func save(_ gym: GymProfile) {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = "請輸入地點名稱"
            return
        }
        perform {
            gym.name = name
            gym.availableEquipmentIDs = draftEquipment.sorted()
            try context.save()
            guard gym.isDefault else { return }
            let affected = try GymStore.affectedFutureDays(gym: gym, from: LocalDate(.now, in: .current), in: context)
            if !affected.isEmpty {
                notice = "接下來有 \(affected.count) 天的課表用到這裡已經沒有的器材。開始訓練時會建議備用動作；要依新的器材重新規劃，請到「計畫」重新生成課表。"
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
        } catch {
            errorMessage = "儲存失敗：\(error.localizedDescription)"
        }
    }
}

/// Template chips and the equipment checklist of a location (docs/ui/05); also the last onboarding step.
struct EquipmentPicker: View {
    let equipment: [Equipment]
    @Binding var selection: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("套用範本")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            FlowLayout(spacing: 10) {
                ForEach(GymTemplate.allCases) { template in
                    let ids = Set(template.equipmentIDs(allEquipment: equipment.map(\.id)))
                    Chip(title: template.title, selected: ids == selection) {
                        selection = ids
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(sorted) { item in
                    let isBodyweight = item.id == Equipment.bodyweightID
                    Toggle(isOn: Binding(
                        get: { isBodyweight || selection.contains(item.id) },
                        set: { on in if on { selection.insert(item.id) } else { selection.remove(item.id) } }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.nameZh).textRole(.body).foregroundStyle(Palette.text)
                            if isBodyweight {
                                Text("永遠可用").textRole(.caption).foregroundStyle(Palette.textSecondary)
                            }
                        }
                    }
                    .toggleStyle(CheckboxToggleStyle())
                    .disabled(isBodyweight)
                    .frame(minHeight: Metrics.minTapSize)
                    Divider().overlay(Palette.divider)
                }
            }
            .padding(.horizontal, Metrics.cardPadding)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
        }
    }

    /// Cardio machines first, then strength machines, cable, free weights, accessories and bodyweight.
    private var sorted: [Equipment] {
        equipment.sorted {
            let left = EquipmentCategory.allCases.firstIndex(of: $0.category)!
            let right = EquipmentCategory.allCases.firstIndex(of: $1.category)!
            return left != right ? left < right : $0.nameZh < $1.nameZh
        }
    }
}

/// Rounded selectable pill, as in docs/ui/05.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .textRole(.body)
                .foregroundStyle(selected ? Palette.onPrimary : Palette.text)
                .padding(.horizontal, 16)
                .frame(minHeight: Metrics.minTapSize)
                .background(selected ? Palette.primary : Palette.card, in: Capsule())
                .overlay(Capsule().stroke(selected ? Color.clear : Palette.inputBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack {
                configuration.label
                Spacer()
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 24))
                    .foregroundStyle(configuration.isOn ? Palette.primary : Palette.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "已勾選" : "未勾選")
    }
}

/// Wraps children onto new lines like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
