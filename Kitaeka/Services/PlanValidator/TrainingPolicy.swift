import Foundation

/// Engineering guard rails from `TrainingPolicy.json` (SPEC §7.1, §8.7). Not a medical or training prescription;
/// the LLM cannot change it.
struct TrainingPolicy: Codable, Hashable, Sendable {
    struct Range: Codable, Hashable, Sendable {
        var min: Int
        var max: Int

        func contains(_ value: Int) -> Bool {
            (min...max).contains(value)
        }
    }

    struct Level: Codable, Hashable, Sendable {
        var maxTrainingDaysPerWeek: Int
        var setsPerExercise: Range
        var repsPerSet: Range
        var restSeconds: Range
        var maxMainExercisesPerDay: Int
        var maxWeeklyDirectSetsPerPrimaryMuscle: Int
        var cardioMainMinutes: Range
        var cardioMainIntensities: [Intensity]
    }

    var policyVersion: Int
    var levels: [String: Level]
    var advancedUsesLevel: String
    var noSamePrimaryMuscleOnConsecutiveDays: Bool
    var sundayToMondayIsConsecutive: Bool
    var minWarmupMinutes: Int
    var minCooldownMinutes: Int
    /// Used when a swap changes between reps and time (SPEC §8.9 替換後).
    var swapDefaults: SwapDefaults

    struct SwapDefaults: Codable, Hashable, Sendable {
        var reps: Int
        var estimatedRepSeconds: Int
        var durationSeconds: Int
    }

    /// The beginner limits of SPEC §8.7, for when the policy file cannot be read.
    static let fallbackLevel = Level(
        maxTrainingDaysPerWeek: 4, setsPerExercise: Range(min: 1, max: 3), repsPerSet: Range(min: 8, max: 15),
        restSeconds: Range(min: 30, max: 180), maxMainExercisesPerDay: 6, maxWeeklyDirectSetsPerPrimaryMuscle: 10,
        cardioMainMinutes: Range(min: 10, max: 30), cardioMainIntensities: [.light, .moderate]
    )

    /// Advanced uses the intermediate limits for now. Every level is checked to exist when loading.
    func level(for experience: Experience) -> Level {
        levels[levelKey(experience)]!
    }

    private func levelKey(_ experience: Experience) -> String {
        experience == .advanced ? advancedUsesLevel : experience.rawValue
    }

    static func loadBundled(from bundle: Bundle = .main) throws -> TrainingPolicy {
        guard let url = bundle.url(forResource: "TrainingPolicy", withExtension: "json") else {
            throw SeedError.missingFile("TrainingPolicy.json")
        }
        let policy = try JSONDecoder().decode(TrainingPolicy.self, from: Data(contentsOf: url))
        for experience in Experience.allCases where policy.levels[policy.levelKey(experience)] == nil {
            throw SeedError.missingFile("TrainingPolicy.json（\(experience.rawValue)）")
        }
        return policy
    }
}
