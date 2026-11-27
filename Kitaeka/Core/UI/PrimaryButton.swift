import SwiftUI

/// Solid green main action, at least 50pt tall (SPEC §4).
struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .textRole(.body, weight: .semibold)
                .frame(maxWidth: .infinity, minHeight: Metrics.primaryButtonHeight)
                .foregroundStyle(Palette.onPrimary)
                .background(Palette.primary, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

/// Outlined secondary action.
struct SecondaryButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .textRole(.body, weight: .semibold)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapSize)
                .foregroundStyle(Palette.primary)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.primary, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    VStack(spacing: 16) {
        PrimaryButton("開始訓練") {}
        SecondaryButton("取消") {}
    }
    .padding(Metrics.screenPadding)
    .background(Palette.background)
}
