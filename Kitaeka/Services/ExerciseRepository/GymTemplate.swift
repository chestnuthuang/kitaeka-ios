import Foundation

/// Starting points for a location's equipment (SPEC §7 地點範本). Only a start; the user ticks the rest.
enum GymTemplate: String, CaseIterable, Identifiable, Sendable {
    case fullGym, dumbbellBench, band, bodyweight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullGym: "完整健身房"
        case .dumbbellBench: "啞鈴＋訓練椅"
        case .band: "彈力帶"
        case .bodyweight: "純徒手"
        }
    }

    /// Bodyweight is always included and always available anyway.
    func equipmentIDs(allEquipment: [String]) -> [String] {
        switch self {
        case .fullGym: allEquipment.sorted()
        case .dumbbellBench: ["bench", "bodyweight", "dumbbell"]
        case .band: ["bodyweight", "resistance_band"]
        case .bodyweight: ["bodyweight"]
        }
    }
}

/// Where today's training happens: a saved location, or a one-off that is never added to the list (SPEC §8.10).
struct TrainingLocation: Codable, Hashable, Sendable {
    /// nil for a one-off location.
    var gymID: UUID?
    var name: String
    var equipmentIDs: [String]

    var equipment: Set<String> {
        Set(equipmentIDs).union([Equipment.bodyweightID])
    }
}
