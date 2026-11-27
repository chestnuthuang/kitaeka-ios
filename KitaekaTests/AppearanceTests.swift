import SwiftUI
import Testing
@testable import Kitaeka

struct AppearanceTests {
    @Test func colorSchemeMapping() {
        #expect(Appearance.system.colorScheme == nil)
        #expect(Appearance.light.colorScheme == .light)
        #expect(Appearance.dark.colorScheme == .dark)
    }

    @Test func storedValuesRoundTrip() {
        for appearance in Appearance.allCases {
            #expect(Appearance(rawValue: appearance.rawValue) == appearance)
        }
        #expect(Appearance(rawValue: "unknown") == nil)
    }

    @Test func semanticColorsExistInAssetCatalog() {
        let names = ["BrandPrimary", "BrandSecondary", "AppBackground", "CardBackground", "TextPrimary",
                     "TextSecondary", "DividerLine", "TintBackground", "InputBorder", "Danger", "OnPrimary"]
        for name in names {
            #expect(UIColor(named: name) != nil, "\(name)")
        }
    }
}
