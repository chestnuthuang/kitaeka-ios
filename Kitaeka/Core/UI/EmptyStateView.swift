import SwiftUI

/// Shown when a screen has nothing to display yet.
struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 36))
                .foregroundStyle(Palette.secondary)
                .accessibilityHidden(true)
            Text(title)
                .textRole(.section)
                .foregroundStyle(Palette.text)
            Text(message)
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .cardStyle()
        .accessibilityElement(children: .combine)
    }
}

/// Large title with an optional settings button, as in docs/ui. The subtitle (e.g. today's date) sits on the
/// title's line so titles stay at the same height on every tab; it drops below only when the line is too narrow.
struct ScreenHeader: View {
    let title: String
    var subtitle: String?
    var onSettings: (() -> Void)?

    var body: some View {
        HStack {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    titleText
                    subtitleText
                }
                VStack(alignment: .leading, spacing: 2) {
                    titleText
                    subtitleText
                }
            }
            Spacer(minLength: 8)
            if let onSettings {
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Palette.primary)
                        .frame(width: Metrics.minTapSize, height: Metrics.minTapSize)
                }
                .accessibilityLabel("設定")
            }
        }
        .frame(minHeight: Metrics.minTapSize)
    }

    private var titleText: some View {
        Text(title)
            .textRole(.title)
            .foregroundStyle(Palette.text)
            .lineLimit(1)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var subtitleText: some View {
        if let subtitle {
            Text(subtitle)
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

#Preview {
    VStack(spacing: 16) {
        ScreenHeader(title: "今日", subtitle: "12/7 星期一") {}
        EmptyStateView(systemImage: "calendar.badge.plus", title: "還沒有課表", message: "說明文字")
    }
    .padding(Metrics.screenPadding)
    .background(Palette.background)
}
