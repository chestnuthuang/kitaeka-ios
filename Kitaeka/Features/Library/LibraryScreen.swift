import SwiftData
import SwiftUI

struct LibraryScreen: View {
    @Query(sort: \Exercise.nameEn) private var exercises: [Exercise]
    @Query private var equipment: [Equipment]

    var body: some View {
        ScreenScroll {
            ScreenHeader(title: "動作")
            if exercises.isEmpty {
                EmptyStateView(
                    systemImage: "dumbbell",
                    title: "動作庫尚未載入",
                    message: "動作與器材資料會在匯入後顯示在這裡。"
                )
            } else {
                ForEach(ExerciseCategory.allCases, id: \.self) { category in
                    let items = exercises.filter { $0.category == category }
                    if !items.isEmpty {
                        section(category, items)
                    }
                }
                if exercises.contains(where: { $0.reviewStatus != .reviewed }) {
                    Text("示範資料，尚未檢核")
                        .textRole(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    private func section(_ category: ExerciseCategory, _ items: [Exercise]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category.title)
                .textRole(.section)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(items) { exercise in
                    ExerciseListRow(exercise: exercise, equipmentNames: equipmentNames(exercise))
                    if exercise.id != items.last?.id {
                        Divider().overlay(Palette.divider)
                    }
                }
            }
            .padding(.horizontal, Metrics.cardPadding)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
        }
    }

    private func equipmentNames(_ exercise: Exercise) -> String {
        let names = Dictionary(uniqueKeysWithValues: equipment.map { ($0.id, $0.nameZh) })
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
        }
        .frame(minHeight: Metrics.minTapSize)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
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
