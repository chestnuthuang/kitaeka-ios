import SwiftData
import SwiftUI

/// Four tabs (SPEC §5). Settings opens from the gear on Today and Plan.
struct RootView: View {
    @State private var showingSettings = false
    @State private var showingOnboarding = false
    @AppStorage(OnboardingStore.completedKey) private var onboardingCompleted = false
    @Query private var profiles: [UserProfile]

    var body: some View {
        TabView {
            Tab {
                TodayScreen(onSettings: { showingSettings = true })
            } label: {
                TabLabel(title: "今日", systemImage: "house")
            }
            Tab {
                PlanScreen(onSettings: { showingSettings = true })
            } label: {
                TabLabel(title: "計畫", systemImage: "calendar")
            }
            Tab {
                LibraryScreen()
            } label: {
                TabLabel(title: "動作", systemImage: "dumbbell")
            }
            Tab {
                ProgressScreen()
            } label: {
                TabLabel(title: "紀錄", systemImage: "chart.bar")
            }
        }
        .tint(Palette.primary)
        .sheet(isPresented: $showingSettings) {
            SettingsScreen()
                .appAppearance()
        }
        // First launch only; existing data counts as already set up (SPEC §3).
        .onAppear {
            if !onboardingCompleted, profiles.isEmpty { showingOnboarding = true }
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingFlow { showingOnboarding = false }
                .appAppearance()
        }
    }
}

/// Outline icon as in docs/ui; the tab bar fills symbols unless told otherwise.
private struct TabLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .environment(\.symbolVariants, .none)
        }
    }
}

/// Scrollable screen body on the app background with the standard side padding.
struct ScreenScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                content
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.vertical, 16)
        }
        .background(Palette.background)
    }
}

#Preview("淺色") {
    RootView()
        .preferredColorScheme(.light)
}

#Preview("深色") {
    RootView()
        .preferredColorScheme(.dark)
}
