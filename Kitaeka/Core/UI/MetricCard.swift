import SwiftUI

/// A labelled number, e.g. 組數 2 (SPEC §4 共用元件).
struct MetricCard: View {
    let title: String
    let value: String
    /// e.g.「另有部分完成 2 次」.
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
            Text(value)
                .textRole(.title)
                .foregroundStyle(Palette.text)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if let caption {
                Text(caption)
                    .textRole(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .cardStyle()
        .accessibilityElement(children: .combine)
    }
}

/// A row of a day's plan: completion mark, name, and sets × reps or minutes.
struct ExerciseRow: View {
    enum Mark {
        case none, partial, done, skipped
        /// Taken out when today was shortened.
        case removed
    }

    let title: String
    let detail: String
    var mark: Mark = .none
    /// e.g.「替換自 腿推」.
    var note: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle([.none, .skipped, .removed].contains(mark) ? Palette.textSecondary : Palette.primary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .textRole(.body)
                    .foregroundStyle([.skipped, .removed].contains(mark) ? Palette.textSecondary : Palette.text)
                    .strikethrough([.skipped, .removed].contains(mark))
                if let note {
                    Text(note)
                        .textRole(.caption)
                        .foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(mark == .skipped ? "略過" : mark == .removed ? "已移除" : detail)
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(.vertical, note == nil ? 0 : 6)
        .frame(minHeight: Metrics.minTapSize)
        .accessibilityElement(children: .combine)
        .accessibilityValue(markLabel)
    }

    private var symbol: String {
        switch mark {
        case .none: "circle"
        case .partial: "circle.lefthalf.filled"
        case .done: "checkmark.circle.fill"
        case .skipped, .removed: "minus.circle"
        }
    }

    private var markLabel: String {
        switch mark {
        case .none: "未完成"
        case .partial: "部分完成"
        case .done: "已完成"
        case .skipped: "已略過"
        case .removed: "今天縮短時移除"
        }
    }
}

/// Thin progress bar.
struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.divider)
                Capsule().fill(Palette.primary)
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Small「示範資料」label for anything built from mock data (SPEC §11).
struct DemoBadge: View {
    var body: some View {
        Text("示範資料")
            .textRole(.caption, weight: .semibold)
            .foregroundStyle(Palette.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Palette.tint, in: Capsule())
    }
}

extension SessionItemSnapshot {
    /// "胸推 Chest Press", "暖身：跑步機快走", "划船機（有氧）".
    var rowTitle: String {
        switch role {
        case .warmup: "暖身：\(nameZh)"
        case .cooldown: "收操：\(nameZh)"
        case .main: trackingMode == .time && intensity != nil ? "\(nameZh)（有氧）" : "\(nameZh) \(nameEn)"
        }
    }

    /// "2 組 × 12", "10 分鐘", "2 組 × 30 秒".
    var rowDetail: String {
        PlanText.detail(trackingMode: trackingMode, sets: sets, reps: reps, durationSeconds: durationSeconds)
    }
}

enum PlanText {
    static func detail(trackingMode: TrackingMode, sets: Int, reps: Int?, durationSeconds: Int?) -> String {
        switch trackingMode {
        case .reps:
            return "\(sets) 組 × \(reps ?? 0)"
        case .time:
            let seconds = durationSeconds ?? 0
            if sets == 1, seconds % 60 == 0 { return "\(seconds / 60) 分鐘" }
            return sets == 1 ? "\(seconds) 秒" : "\(sets) 組 × \(seconds) 秒"
        }
    }

    /// "07:34"
    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
