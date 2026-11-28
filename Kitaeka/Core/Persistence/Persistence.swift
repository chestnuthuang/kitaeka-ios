import Foundation
import SwiftData

/// Which bundled seed version has been imported. A single row.
@Model
final class SeedState {
    var version: Int
    var importedAt: Date

    init(version: Int, importedAt: Date) {
        self.version = version
        self.importedAt = importedAt
    }
}

enum Persistence {
    static let models: [any PersistentModel.Type] = [
        UserProfile.self,
        Equipment.self,
        GymProfile.self,
        Exercise.self,
        MonthlyConstraints.self,
        WorkoutPlan.self,
        WorkoutDay.self,
        WorkoutSession.self,
        SetLog.self,
        SeedState.self,
        AIUsageRecord.self,
    ]

    /// `url` overrides the default store location, e.g. for tests that reopen the same store.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let configuration = if let url {
            ModelConfiguration(url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: Schema(models), configurations: configuration)
    }
}
