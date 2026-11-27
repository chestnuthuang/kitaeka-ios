import Foundation
import SwiftData

/// Equipment as it appears in `equipment.json` and in backups.
struct EquipmentRecord: Codable, Hashable, Sendable {
    var id: String
    var nameZh: String
    var nameEn: String
    var category: EquipmentCategory
}

@Model
final class Equipment {
    /// Bodyweight is always available, whatever a location has ticked (SPEC §7).
    static let bodyweightID = "bodyweight"

    @Attribute(.unique) var id: String
    var nameZh: String
    var nameEn: String
    var category: EquipmentCategory

    init(_ record: EquipmentRecord) {
        id = record.id
        nameZh = record.nameZh
        nameEn = record.nameEn
        category = record.category
    }

    func applySeedUpdate(_ record: EquipmentRecord) {
        nameZh = record.nameZh
        nameEn = record.nameEn
        category = record.category
    }

    var record: EquipmentRecord {
        EquipmentRecord(id: id, nameZh: nameZh, nameEn: nameEn, category: category)
    }
}

/// A place the user trains, with the equipment they have ticked there.
@Model
final class GymProfile {
    @Attribute(.unique) var id: UUID
    var name: String
    var availableEquipmentIDs: [String]
    var isDefault: Bool
    var createdAt: Date

    init(id: UUID = UUID(), name: String, availableEquipmentIDs: [String], isDefault: Bool, createdAt: Date) {
        self.id = id
        self.name = name
        self.availableEquipmentIDs = availableEquipmentIDs
        self.isDefault = isDefault
        self.createdAt = createdAt
    }

    func hasEquipment(_ equipmentID: String) -> Bool {
        equipmentID == Equipment.bodyweightID || availableEquipmentIDs.contains(equipmentID)
    }
}
