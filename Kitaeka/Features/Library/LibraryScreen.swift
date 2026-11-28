import SwiftData
import SwiftUI

/// The exercise library with search and filters (SPEC §5.4, docs/ui/04). Each exercise opens its details and
/// review.
struct LibraryScreen: View {
    @Query(sort: \Exercise.nameEn) private var exercises: [Exercise]
    @Query private var equipment: [Equipment]

    @State private var search = ""
    @State private var category: ExerciseCategory?
    @State private var review: ReviewStatus?
    @State private var equipmentID: String?
    @State private var muscle: Muscle?

    var body: some View {
        NavigationStack {
            ScreenScroll {
                ScreenHeader(title: "動作")
                filters
                if exercises.isEmpty {
                    EmptyStateView(systemImage: "dumbbell", title: "動作庫尚未載入", message: "動作與器材資料會在匯入後顯示在這裡。")
                } else if filtered.isEmpty {
                    Text("沒有符合條件的動作。")
                        .textRole(.secondary)
                        .foregroundStyle(Palette.textSecondary)
                } else {
                    list
                }
                Text("已檢核 \(exercises.filter { $0.reviewStatus == .reviewed }.count) / \(exercises.count)。只有已檢核的動作會進入 AI 課表。")
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            .navigationDestination(for: Exercise.self) { ExerciseDetailScreen(exercise: $0) }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var filtered: [Exercise] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return exercises.filter { exercise in
            (query.isEmpty || exercise.nameZh.localizedCaseInsensitiveContains(query) || exercise.nameEn.localizedCaseInsensitiveContains(query))
                && (category == nil || exercise.category == category)
                && (review == nil || exercise.reviewStatus == review)
                && (equipmentID == nil || exercise.equipmentIDs.contains(equipmentID!))
                && (muscle == nil || exercise.primaryMuscles.contains(muscle!) || exercise.secondaryMuscles.contains(muscle!))
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 10) {
            // In the page rather than `.searchable`, which needs the navigation bar this tab hides.
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.textSecondary)
                TextField("搜尋中文或英文名稱", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(Palette.textSecondary)
                        .accessibilityLabel("清除搜尋")
                }
            }
            .textRole(.body)
            .padding(.horizontal, 12)
            .frame(minHeight: Metrics.minTapSize)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
            FlowLayout(spacing: 8) {
                Chip(title: "全部", selected: category == nil) { category = nil }
                ForEach(ExerciseCategory.allCases, id: \.self) { item in
                    Chip(title: item.title, selected: category == item) { category = item }
                }
            }
            FlowLayout(spacing: 8) {
                Menu {
                    Button("全部") { review = nil }
                    ForEach(ReviewStatus.allCases, id: \.self) { status in Button(status.title) { review = status } }
                } label: {
                    filterLabel(review?.title ?? "檢核狀態", active: review != nil)
                }
                Menu {
                    Button("全部") { equipmentID = nil }
                    ForEach(equipment.sorted { $0.nameZh < $1.nameZh }) { item in Button(item.nameZh) { equipmentID = item.id } }
                } label: {
                    filterLabel(equipment.first { $0.id == equipmentID }?.nameZh ?? "器材", active: equipmentID != nil)
                }
                Menu {
                    Button("全部") { muscle = nil }
                    ForEach(Muscle.allCases, id: \.self) { item in Button(item.title) { muscle = item } }
                } label: {
                    filterLabel(muscle?.title ?? "肌群", active: muscle != nil)
                }
            }
        }
    }

    private func filterLabel(_ title: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "chevron.down").font(.caption)
        }
        .textRole(.secondary)
        .foregroundStyle(active ? Palette.onPrimary : Palette.text)
        .padding(.horizontal, 14)
        .frame(minHeight: Metrics.minTapSize)
        .background(active ? Palette.primary : Palette.card, in: Capsule())
        .overlay(Capsule().stroke(active ? Color.clear : Palette.inputBorder, lineWidth: 1))
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(filtered) { exercise in
                NavigationLink(value: exercise) {
                    ExerciseListRow(exercise: exercise, equipmentNames: equipmentNames(exercise))
                }
                .buttonStyle(.plain)
                if exercise.id != filtered.last?.id {
                    Divider().overlay(Palette.divider)
                }
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
    }

    private func equipmentNames(_ exercise: Exercise) -> String {
        let names = Dictionary(equipment.map { ($0.id, $0.nameZh) }, uniquingKeysWith: { first, _ in first })
        return exercise.equipmentIDs.compactMap { names[$0] }.joined(separator: "＋")
    }
}

private struct ExerciseListRow: View {
    let exercise: Exercise
    let equipmentNames: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.nameZh)
                    .textRole(.body)
                    .foregroundStyle(Palette.text)
                Text("\(exercise.nameEn)・\(equipmentNames)")
                    .textRole(.secondary)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            Label(exercise.reviewStatus.title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .textRole(.caption)
                .foregroundStyle(exercise.reviewStatus == .reviewed ? Palette.primary : Palette.textSecondary)
            Image(systemName: "chevron.right")
                .foregroundStyle(Palette.textSecondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Metrics.minTapSize)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch exercise.reviewStatus {
        case .reviewed: "checkmark.seal.fill"
        case .unverified: "circle.dashed"
        case .rejected: "xmark.circle"
        }
    }
}

extension ExerciseCategory {
    var title: String {
        switch self {
        case .strength: "重訓"
        case .cardio: "有氧"
        case .mobility: "伸展"
        }
    }
}

#Preview {
    let container = try! Persistence.makeContainer(inMemory: true)
    try! SeedImporter.importIfNeeded(into: container.mainContext)
    return LibraryScreen()
        .modelContainer(container)
}
