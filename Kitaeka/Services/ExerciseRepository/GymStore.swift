import Foundation
import SwiftData

/// Saved training locations (SPEC §5.4, §8.10). Sessions keep their own copy of name and equipment, so editing or
/// deleting a location never changes history.
@MainActor
enum GymStore {
    /// The default location, creating「完整健身房」with everything ticked when there is none yet.
    static func defaultGym(in context: ModelContext, now: Date) throws -> GymProfile {
        let gyms = try context.fetch(FetchDescriptor<GymProfile>(sortBy: [SortDescriptor(\.createdAt)]))
        if let gym = gyms.first(where: \.isDefault) ?? gyms.first {
            return gym
        }
        return try create(from: .fullGym, in: context, now: now)
    }

    @discardableResult
    static func create(from template: GymTemplate, name: String? = nil, in context: ModelContext, now: Date) throws -> GymProfile {
        let all = try context.fetch(FetchDescriptor<Equipment>()).map(\.id)
        let isFirst = try context.fetchCount(FetchDescriptor<GymProfile>()) == 0
        let gym = GymProfile(name: name ?? template.title, availableEquipmentIDs: template.equipmentIDs(allEquipment: all), isDefault: isFirst, createdAt: now)
        context.insert(gym)
        try context.save()
        return gym
    }

    static func setDefault(_ gym: GymProfile, in context: ModelContext) throws {
        for other in try context.fetch(FetchDescriptor<GymProfile>()) {
            other.isDefault = other.id == gym.id
        }
        try context.save()
    }

    /// The oldest remaining location becomes the default when the default one is deleted.
    static func delete(_ gym: GymProfile, in context: ModelContext) throws {
        let wasDefault = gym.isDefault
        context.delete(gym)
        if wasDefault, let next = try context.fetch(FetchDescriptor<GymProfile>(sortBy: [SortDescriptor(\.createdAt)])).first(where: { $0.id != gym.id }) {
            next.isDefault = true
        }
        try context.save()
    }

    /// 「這裡沒有這台」: removes the equipment from the saved location (SPEC §8.9 訓練中).
    static func removeEquipment(_ equipmentIDs: [String], fromGym gymID: UUID?, in context: ModelContext) throws {
        guard let gymID, let gym = try context.fetch(FetchDescriptor<GymProfile>(predicate: #Predicate { $0.id == gymID })).first else { return }
        gym.availableEquipmentIDs.removeAll { equipmentIDs.contains($0) }
        try context.save()
    }

    static func location(_ gym: GymProfile) -> TrainingLocation {
        TrainingLocation(gymID: gym.id, name: gym.name, equipmentIDs: gym.availableEquipmentIDs)
    }

    /// Future planned days of active plans that use equipment `gym` no longer has, so the user can decide to
    /// re-plan (SPEC §5.4). Only meaningful for the default location, which plans are built for.
    static func affectedFutureDays(gym: GymProfile, from today: LocalDate, in context: ModelContext) throws -> [WorkoutDay] {
        let activeIDs = Set(try context.fetch(FetchDescriptor<WorkoutPlan>()).filter { $0.status == .active }.map(\.id))
        let trainedIDs = Set(try context.fetch(FetchDescriptor<WorkoutSession>()).compactMap(\.workoutDayID))
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0.record) })
        let equipment = GymStore.location(gym).equipment
        let todayString = today.string
        return try context.fetch(FetchDescriptor<WorkoutDay>(predicate: #Predicate { $0.localDate >= todayString }, sortBy: [SortDescriptor(\.localDate)]))
            .filter { day in
                activeIDs.contains(day.planID) && !trainedIDs.contains(day.id) && day.items.contains { item in
                    exercises[item.exerciseID].map { !AlternativeFinder.isAvailable($0, equipment: equipment) } ?? false
                }
            }
    }
}

/// Today's chosen location; resets to the default location on another day.
enum TodayLocationStore {
    static let key = "todayLocation"

    private struct Stored: Codable {
        var date: String
        var location: TrainingLocation
    }

    static func load(for today: LocalDate, defaults: UserDefaults = .standard) -> TrainingLocation? {
        guard let data = defaults.data(forKey: key), let stored = try? JSONDecoder().decode(Stored.self, from: data), stored.date == today.string else { return nil }
        return stored.location
    }

    static func save(_ location: TrainingLocation, for today: LocalDate, defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(Stored(date: today.string, location: location)), forKey: key)
    }
}
