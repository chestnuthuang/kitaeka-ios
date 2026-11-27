import Foundation

// Fixed vocabularies from SPEC §6. Raw values are what the seed, AI output and backups use; decoding an unknown
// value throws, which is how "未知詞彙在匯入時視為錯誤" is enforced.

enum ExerciseCategory: String, Codable, CaseIterable, Sendable {
    case strength, cardio, mobility
}

enum TrackingMode: String, Codable, CaseIterable, Sendable {
    case reps, time
}

enum Difficulty: String, Codable, CaseIterable, Sendable {
    case beginner, intermediate, advanced
}

enum MovementPattern: String, Codable, CaseIterable, Sendable {
    case squat, hinge, lunge
    case horizontalPush = "horizontal_push"
    case verticalPush = "vertical_push"
    case horizontalPull = "horizontal_pull"
    case verticalPull = "vertical_pull"
    case core, isolation, locomotion, mobility
}

enum Muscle: String, Codable, CaseIterable, Sendable {
    case chest, lats
    case upperBack = "upper_back"
    case lowerBack = "lower_back"
    case shoulders, biceps, triceps, forearms, abs, obliques, glutes, quadriceps, hamstrings, adductors, calves
}

enum RestrictionTag: String, Codable, CaseIterable, Sendable {
    case overhead
    case gripRequired = "grip_required"
    case spinalLoading = "spinal_loading"
    case spinalFlexion = "spinal_flexion"
    case deepKneeFlexion = "deep_knee_flexion"
    case kneeLoad = "knee_load"
    case wristLoad = "wrist_load"
    case shoulderLoad = "shoulder_load"
    case impact
    case balanceRequired = "balance_required"
    case floorRequired = "floor_required"
    case proneOrSupine = "prone_or_supine"
}

/// Cardio only.
enum Intensity: String, Codable, CaseIterable, Comparable, Sendable {
    case light, moderate, vigorous

    static func < (lhs: Intensity, rhs: Intensity) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }

    var title: String {
        switch self {
        case .light: "輕鬆"
        case .moderate: "中等"
        case .vigorous: "激烈"
        }
    }

    /// Talk test (SPEC §7.1).
    var talkTest: String {
        switch self {
        case .light: "可以正常聊天。"
        case .moderate: "能說話，但沒辦法唱歌。"
        case .vigorous: "只能說幾個字。"
        }
    }
}

enum ReviewStatus: String, Codable, CaseIterable, Sendable {
    case unverified, reviewed, rejected
}

enum ExerciseRole: String, Codable, CaseIterable, Sendable {
    case warmup, main, cooldown
}

enum EquipmentCategory: String, Codable, CaseIterable, Sendable {
    case cardioMachine = "cardio_machine"
    case strengthMachine = "strength_machine"
    case cable
    case freeWeight = "free_weight"
    case accessory
    case bodyweight
}

enum Goal: String, Codable, CaseIterable, Sendable {
    case fatLoss = "fat_loss"
    case fitness
    case strength
    case habit

    var title: String {
        switch self {
        case .fatLoss: "減脂"
        case .fitness: "體能"
        case .strength: "肌力"
        case .habit: "維持習慣"
        }
    }
}

enum Experience: String, Codable, CaseIterable, Sendable {
    case beginner, intermediate, advanced

    var title: String {
        switch self {
        case .beginner: "新手"
        case .intermediate: "中階"
        case .advanced: "進階"
        }
    }
}

enum CardioMode: String, Codable, CaseIterable, Sendable {
    case required, optional, none
}

enum CardioFrequency: String, Codable, CaseIterable, Sendable {
    case every, twice
}

enum PlanStatus: String, Codable, CaseIterable, Sendable {
    case draft, active, archived
}

enum DayType: String, Codable, CaseIterable, Sendable {
    case training, rest
}

enum SessionStatus: String, Codable, CaseIterable, Sendable {
    case inProgress, completed, partial, abandoned
}

enum SetStatus: String, Codable, CaseIterable, Sendable {
    case done, skipped
}

enum Feedback: String, Codable, CaseIterable, Sendable {
    case easy, appropriate, hard

    var title: String {
        switch self {
        case .easy: "太輕鬆"
        case .appropriate: "剛剛好"
        case .hard: "太吃力"
        }
    }
}

/// ISO weekday, 1 = Monday … 7 = Sunday.
typealias ISOWeekday = Int
