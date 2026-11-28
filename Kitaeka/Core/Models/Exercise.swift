import Foundation
import SwiftData

/// A bundled image and where it came from (SPEC §7 動作圖片). Images without complete licensing are not kept.
struct ExerciseImage: Codable, Hashable, Sendable {
    var file: String
    var author: String
    var license: String
    var licenseURL: String
    var sourceURL: String
    var modified: Bool
}

/// A MET value with its 2024 Adult Compendium code.
struct METEntry: Codable, Hashable, Sendable {
    var value: Double
    var sourceCode: String
}

/// Cardio MET per intensity; nil where no suitable value has been found.
struct METByIntensity: Codable, Hashable, Sendable {
    var light: METEntry?
    var moderate: METEntry?
    var vigorous: METEntry?

    subscript(intensity: Intensity) -> METEntry? {
        switch intensity {
        case .light: light
        case .moderate: moderate
        case .vigorous: vigorous
        }
    }
}

/// The exercise as it appears in `exercises.json` and in backups (SPEC §7 JSON example).
struct ExerciseRecord: Codable, Hashable, Sendable {
    var id: String
    var nameZh: String
    var nameEn: String
    var category: ExerciseCategory
    var equipmentIDs: [String]
    var primaryMuscles: [Muscle]
    var secondaryMuscles: [Muscle]
    var movementPattern: MovementPattern
    var difficulty: Difficulty
    var trackingMode: TrackingMode
    var isPerSide: Bool
    var allowedRoles: [ExerciseRole]
    var restrictionTags: [RestrictionTag]
    var tagsReviewed: Bool
    var instructions: [String]
    var cautions: [String]
    var images: [ExerciseImage]
    var videoURL: String?
    var videoCheckedAt: Date?
    var sourceURL: String?
    var license: String?
    var metValue: Double?
    var metSourceCode: String?
    var metByIntensity: METByIntensity?
    var reviewStatus: ReviewStatus
    var reviewedAt: Date?
    /// The user changed the steps, cautions, source or licence; a newer seed then leaves them alone. Optional so
    /// the seed files and older backups need not carry it.
    var userEdited: Bool?
}

@Model
final class Exercise {
    @Attribute(.unique) var id: String
    var nameZh: String
    var nameEn: String
    var category: ExerciseCategory
    var equipmentIDs: [String]
    var primaryMuscles: [Muscle]
    var secondaryMuscles: [Muscle]
    var movementPattern: MovementPattern
    var difficulty: Difficulty
    var trackingMode: TrackingMode
    var isPerSide: Bool
    var allowedRoles: [ExerciseRole]
    var restrictionTags: [RestrictionTag]
    var tagsReviewed: Bool
    var instructions: [String]
    var cautions: [String]
    /// JSON of `[ExerciseImage]`; see `StoredJSON`.
    var imagesData = Data()
    var videoURL: String?
    var videoCheckedAt: Date?
    var sourceURL: String?
    var license: String?
    var metValue: Double?
    var metSourceCode: String?
    /// JSON of `METByIntensity`; see `StoredJSON`.
    var metByIntensityData: Data?
    var reviewStatus: ReviewStatus
    var reviewedAt: Date?
    var userEdited = false

    var images: [ExerciseImage] {
        get { StoredJSON.decode([ExerciseImage].self, from: imagesData) ?? [] }
        set { imagesData = StoredJSON.encode(newValue) }
    }

    var metByIntensity: METByIntensity? {
        get { metByIntensityData.flatMap { StoredJSON.decode(METByIntensity.self, from: $0) } }
        set { metByIntensityData = newValue.map(StoredJSON.encode) }
    }

    init(_ record: ExerciseRecord) {
        id = record.id
        nameZh = record.nameZh
        nameEn = record.nameEn
        category = record.category
        equipmentIDs = record.equipmentIDs
        primaryMuscles = record.primaryMuscles
        secondaryMuscles = record.secondaryMuscles
        movementPattern = record.movementPattern
        difficulty = record.difficulty
        trackingMode = record.trackingMode
        isPerSide = record.isPerSide
        allowedRoles = record.allowedRoles
        restrictionTags = record.restrictionTags
        tagsReviewed = record.tagsReviewed
        instructions = record.instructions
        cautions = record.cautions
        imagesData = StoredJSON.encode(record.images)
        videoURL = record.videoURL
        videoCheckedAt = record.videoCheckedAt
        sourceURL = record.sourceURL
        license = record.license
        metValue = record.metValue
        metSourceCode = record.metSourceCode
        metByIntensityData = record.metByIntensity.map(StoredJSON.encode)
        reviewStatus = record.reviewStatus
        reviewedAt = record.reviewedAt
        userEdited = record.userEdited ?? false
    }

    /// Refreshes bundled content from a newer seed while keeping what the user has set: review status, reviewed
    /// restriction tags, the video they checked and text they edited (SPEC §12: 升版時更新內建資料，不覆蓋使用者紀錄).
    func applySeedUpdate(_ record: ExerciseRecord) {
        // An exercise the user never touched follows the seed's review state (SPEC §7: Alvin accepts the drafts).
        if !userEdited, reviewStatus == .unverified {
            reviewStatus = record.reviewStatus
            reviewedAt = record.reviewedAt
            tagsReviewed = record.tagsReviewed
            restrictionTags = record.restrictionTags
        }
        nameZh = record.nameZh
        nameEn = record.nameEn
        category = record.category
        equipmentIDs = record.equipmentIDs
        primaryMuscles = record.primaryMuscles
        secondaryMuscles = record.secondaryMuscles
        movementPattern = record.movementPattern
        difficulty = record.difficulty
        trackingMode = record.trackingMode
        isPerSide = record.isPerSide
        allowedRoles = record.allowedRoles
        if !tagsReviewed {
            restrictionTags = record.restrictionTags
        }
        if !userEdited {
            instructions = record.instructions
            cautions = record.cautions
            sourceURL = record.sourceURL
            license = record.license
        }
        images = record.images
        if videoCheckedAt == nil {
            videoURL = record.videoURL
        }
        metValue = record.metValue
        metSourceCode = record.metSourceCode
        metByIntensity = record.metByIntensity
    }

    var record: ExerciseRecord {
        ExerciseRecord(
            id: id, nameZh: nameZh, nameEn: nameEn, category: category, equipmentIDs: equipmentIDs,
            primaryMuscles: primaryMuscles, secondaryMuscles: secondaryMuscles, movementPattern: movementPattern,
            difficulty: difficulty, trackingMode: trackingMode, isPerSide: isPerSide, allowedRoles: allowedRoles,
            restrictionTags: restrictionTags, tagsReviewed: tagsReviewed, instructions: instructions,
            cautions: cautions, images: images, videoURL: videoURL, videoCheckedAt: videoCheckedAt,
            sourceURL: sourceURL, license: license, metValue: metValue, metSourceCode: metSourceCode,
            metByIntensity: metByIntensity, reviewStatus: reviewStatus, reviewedAt: reviewedAt, userEdited: userEdited
        )
    }

    /// Only reviewed exercises with reviewed tags may enter an AI plan in real mode (SPEC §7 檢核門檻).
    var isPlanEligible: Bool {
        reviewStatus == .reviewed && tagsReviewed
    }
}
