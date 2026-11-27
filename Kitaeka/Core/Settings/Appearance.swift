import SwiftUI

/// Light or dark for the whole app, including sheets and full-screen covers (SPEC §4).
enum Appearance: String, CaseIterable, Identifiable, Codable, Sendable {
    case system, light, dark

    static let storageKey = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟隨系統"
        case .light: "淺色"
        case .dark: "深色"
        }
    }

    /// nil follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private struct AppAppearanceModifier: ViewModifier {
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    func body(content: Content) -> some View {
        content.preferredColorScheme(appearance.colorScheme)
    }
}

extension View {
    /// Applies the user's appearance choice. Use on the root view and on every sheet or cover's content.
    func appAppearance() -> some View {
        modifier(AppAppearanceModifier())
    }
}
