import SwiftUI

/// Monday-first month grid (SPEC §5.3, docs/ui/11). Training days have a light green fill; status is shown by a
/// symbol as well as colour.
struct MonthlyCalendar: View {
    let month: LocalDate
    @Binding var selected: LocalDate
    /// nil for dates without a planned day.
    let status: (LocalDate) -> DayStatus?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    private static let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Self.weekdays, id: \.self) { name in
                    Text(name)
                        .textRole(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(month.firstOfMonth.isoWeekday - 1), id: \.self) { _ in
                    Color.clear.frame(height: 48)
                }
                ForEach(month.firstOfMonth.through(month.lastOfMonth), id: \.self) { date in
                    cell(date)
                }
            }
            legend
        }
    }

    private func cell(_ date: LocalDate) -> some View {
        let state = status(date)
        let isSelected = date == selected
        let isTraining = state != nil && state != .rest
        return Button {
            selected = date
        } label: {
            VStack(spacing: 2) {
                Text("\(date.day)")
                    .textRole(.body)
                Image(systemName: Self.symbol(state) ?? "circle.fill")
                    .font(.system(size: 9, weight: .bold))
                    .opacity(Self.symbol(state) == nil ? 0 : 1)
            }
            .foregroundStyle(isSelected ? Palette.onPrimary : Palette.text)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Palette.primary : isTraining ? Palette.tint : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date.month) 月 \(date.day) 日，\(Self.label(state))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach([DayStatus.scheduled, .completed, .partial, .missed], id: \.self) { state in
                HStack(spacing: 4) {
                    Image(systemName: Self.symbol(state)!).font(.system(size: 9, weight: .bold))
                    Text(Self.label(state))
                }
            }
        }
        .textRole(.caption)
        .foregroundStyle(Palette.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func symbol(_ state: DayStatus?) -> String? {
        switch state {
        case .scheduled: "circle.fill"
        case .inProgress: "circle.dotted"
        case .completed: "checkmark"
        case .partial: "circle.lefthalf.filled"
        case .missed: "xmark"
        case .rest, nil: nil
        }
    }

    static func label(_ state: DayStatus?) -> String {
        switch state {
        case .scheduled: "訓練日"
        case .inProgress: "進行中"
        case .completed: "完成"
        case .partial: "部分完成"
        case .missed: "未完成"
        case .rest: "休息"
        case nil: "沒有課表"
        }
    }
}

/// 「‹ 2026 年 12 月 ›」
struct MonthSwitcher: View {
    @Binding var month: LocalDate

    var body: some View {
        HStack(spacing: 16) {
            Button {
                month = month.firstOfMonth.adding(days: -1).firstOfMonth
            } label: {
                Image(systemName: "chevron.left").frame(width: Metrics.minTapSize, height: Metrics.minTapSize)
            }
            .accessibilityLabel("上個月")
            Text(verbatim: "\(month.year) 年 \(month.month) 月")
                .textRole(.section)
                .foregroundStyle(Palette.text)
            Button {
                month = month.lastOfMonth.adding(days: 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: Metrics.minTapSize, height: Metrics.minTapSize)
            }
            .accessibilityLabel("下個月")
            Spacer()
        }
        .foregroundStyle(Palette.primary)
    }
}
