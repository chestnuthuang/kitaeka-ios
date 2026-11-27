import Foundation
import SwiftData

/// A bundled seed file: `{"seedVersion": 1, "items": [...]}`.
struct SeedFile<Item: Codable & Sendable>: Codable, Sendable {
    var seedVersion: Int
    var items: [Item]
}

enum SeedError: LocalizedError, Equatable {
    case missingFile(String)
    case versionMismatch
    case duplicateID(String)
    case unknownEquipment(exerciseID: String, equipmentID: String)

    var errorDescription: String? {
        switch self {
        case .missingFile(let name): "找不到內建資料 \(name)"
        case .versionMismatch: "內建器材與動作資料的版本不一致"
        case .duplicateID(let id): "內建資料有重複的 ID：\(id)"
        case .unknownEquipment(let exerciseID, let equipmentID): "動作 \(exerciseID) 使用了不存在的器材 \(equipmentID)"
        }
    }
}

/// Imports the bundled equipment and exercises. Runs at every launch but only writes when the bundled version is
/// newer than the imported one; records are matched by ID so importing again never duplicates them.
@MainActor
enum SeedImporter {
    struct Bundled: Sendable {
        var equipment: SeedFile<EquipmentRecord>
        var exercises: SeedFile<ExerciseRecord>

        var version: Int { exercises.seedVersion }
    }

    nonisolated static func loadBundled(from bundle: Bundle = .main) throws -> Bundled {
        Bundled(
            equipment: try decode("equipment", from: bundle),
            exercises: try decode("exercises", from: bundle)
        )
    }

    /// Returns true when it wrote anything.
    @discardableResult
    static func importIfNeeded(into context: ModelContext, bundle: Bundle = .main, now: Date = .now) throws -> Bool {
        try importSeed(loadBundled(from: bundle), into: context, now: now)
    }

    @discardableResult
    static func importSeed(_ seed: Bundled, into context: ModelContext, now: Date = .now) throws -> Bool {
        try validate(seed)
        let state = try context.fetch(FetchDescriptor<SeedState>()).first
        if let state, state.version >= seed.version { return false }

        let existingEquipment = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Equipment>()).map { ($0.id, $0) })
        for record in seed.equipment.items {
            if let equipment = existingEquipment[record.id] {
                equipment.applySeedUpdate(record)
            } else {
                context.insert(Equipment(record))
            }
        }

        // Exercises no longer in the seed stay: plans and history may still refer to them.
        let existingExercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        for record in seed.exercises.items {
            if let exercise = existingExercises[record.id] {
                exercise.applySeedUpdate(record)
            } else {
                context.insert(Exercise(record))
            }
        }

        if let state {
            state.version = seed.version
            state.importedAt = now
        } else {
            context.insert(SeedState(version: seed.version, importedAt: now))
        }
        try context.save()
        return true
    }

    nonisolated static func validate(_ seed: Bundled) throws {
        guard seed.equipment.seedVersion == seed.exercises.seedVersion else { throw SeedError.versionMismatch }
        let equipmentIDs = try uniqueIDs(seed.equipment.items.map(\.id))
        _ = try uniqueIDs(seed.exercises.items.map(\.id))
        for exercise in seed.exercises.items {
            for equipmentID in exercise.equipmentIDs where !equipmentIDs.contains(equipmentID) {
                throw SeedError.unknownEquipment(exerciseID: exercise.id, equipmentID: equipmentID)
            }
        }
    }

    nonisolated private static func uniqueIDs(_ ids: [String]) throws -> Set<String> {
        var seen = Set<String>()
        for id in ids where !seen.insert(id).inserted {
            throw SeedError.duplicateID(id)
        }
        return seen
    }

    nonisolated private static func decode<Item>(_ name: String, from bundle: Bundle) throws -> SeedFile<Item> {
        guard let url = bundle.url(forResource: name, withExtension: "json") else { throw SeedError.missingFile("\(name).json") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SeedFile<Item>.self, from: Data(contentsOf: url))
    }
}
