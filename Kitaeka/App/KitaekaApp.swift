import SwiftData
import SwiftUI

@main
struct KitaekaApp: App {
    private let container: Result<ModelContainer, Error>

    init() {
        container = Result { try Persistence.makeContainer() }
    }

    var body: some Scene {
        WindowGroup {
            switch container {
            case .success(let container):
                RootView()
                    .appAppearance()
                    .modelContainer(container)
                    .task { importSeed(into: container) }
            case .failure(let error):
                StartupErrorView(message: "無法開啟本機資料庫：\(error.localizedDescription)")
                    .appAppearance()
            }
        }
    }

    private func importSeed(into container: ModelContainer) {
        do {
            try SeedImporter.importIfNeeded(into: container.mainContext)
        } catch {
            // Existing data stays usable; the library shows whatever was imported before.
            print("Seed import failed: \(error.localizedDescription)")
        }
    }
}

private struct StartupErrorView: View {
    let message: String

    var body: some View {
        EmptyStateView(systemImage: "exclamationmark.triangle", title: "無法啟動", message: message)
            .padding(Metrics.screenPadding)
            .frame(maxHeight: .infinity)
            .background(Palette.background)
    }
}
