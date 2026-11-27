import SwiftUI

/// Semantic colors from the asset catalog (SPEC §4). Each has a light and a dark value.
enum Palette {
    static let primary = Color("BrandPrimary")
    static let secondary = Color("BrandSecondary")
    static let background = Color("AppBackground")
    static let card = Color("CardBackground")
    static let text = Color("TextPrimary")
    static let textSecondary = Color("TextSecondary")
    static let divider = Color("DividerLine")
    /// Light green fill, e.g. training days on the calendar.
    static let tint = Color("TintBackground")
    static let inputBorder = Color("InputBorder")
    static let danger = Color("Danger")
    /// Text on a filled primary button.
    static let onPrimary = Color("OnPrimary")
}

/// Spacing and shape from SPEC §4.
enum Metrics {
    static let screenPadding: CGFloat = 20
    static let cardPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 20
    static let cornerRadius: CGFloat = 16
    static let primaryButtonHeight: CGFloat = 50
    static let minTapSize: CGFloat = 44
}

/// SPEC §4 type sizes, scaled with Dynamic Type.
enum TextRole {
    case title, section, body, secondary, caption

    fileprivate var size: CGFloat {
        switch self {
        case .title: 32
        case .section: 18
        case .body: 16
        case .secondary: 14
        case .caption: 13
        }
    }

    fileprivate var weight: Font.Weight {
        switch self {
        case .title: .bold
        case .section: .semibold
        default: .regular
        }
    }

    fileprivate var relativeTo: Font.TextStyle {
        switch self {
        case .title: .largeTitle
        case .section: .headline
        case .body: .body
        case .secondary: .subheadline
        case .caption: .footnote
        }
    }
}

private struct ScaledTextRole: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(_ role: TextRole, weight: Font.Weight?) {
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.relativeTo)
        self.weight = weight ?? role.weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}

extension View {
    func textRole(_ role: TextRole, weight: Font.Weight? = nil) -> some View {
        modifier(ScaledTextRole(role, weight: weight))
    }

    /// White rounded card on the screen background.
    func cardStyle() -> some View {
        padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
    }
}
