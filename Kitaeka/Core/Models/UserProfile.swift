import Foundation
import SwiftData

@Model
final class UserProfile {
    @Attribute(.unique) var id: UUID
    var heightCm: Double?
    var weightKg: Double?
    var goals: [Goal]
    var experience: Experience
    var preferredWeekdays: [ISOWeekday]
    var defaultMinutes: Int
    var hasHealthConcern: Bool
    var professionalClearanceNote: String?
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        heightCm: Double? = nil,
        weightKg: Double? = nil,
        goals: [Goal],
        experience: Experience,
        preferredWeekdays: [ISOWeekday],
        defaultMinutes: Int,
        hasHealthConcern: Bool = false,
        professionalClearanceNote: String? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.goals = goals
        self.experience = experience
        self.preferredWeekdays = preferredWeekdays
        self.defaultMinutes = defaultMinutes
        self.hasHealthConcern = hasHealthConcern
        self.professionalClearanceNote = professionalClearanceNote
        self.updatedAt = updatedAt
    }
}

/// The confirmed constraints of one month, as stored on the month and copied into each plan version.
struct ConstraintsSnapshot: Codable, Hashable, Sendable {
    var monthKey: String
    var rawText: String
    var goals: [Goal]
    /// Minutes per ISO weekday; index 0 is Monday, 0 minutes means no training that day.
    var weekdayTimeLimits: [Int]
    var excludedExerciseIDs: [String]
    var excludedEquipmentIDs: [String]
    var excludedTags: [RestrictionTag]
    var requiredRestDays: [ISOWeekday]
    var cardioMode: CardioMode
    var cardioFrequency: CardioFrequency?
    var professionalRestrictions: String

    func timeLimitMinutes(for weekday: ISOWeekday) -> Int {
        weekdayTimeLimits[weekday - 1]
    }
}

@Model
final class MonthlyConstraints {
    @Attribute(.unique) var id: UUID
    /// "YYYY-MM"
    var monthKey: String
    var rawText: String
    var goals: [Goal]
    /// Minutes per ISO weekday; index 0 is Monday.
    var weekdayTimeLimits: [Int]
    var excludedExerciseIDs: [String]
    var excludedEquipmentIDs: [String]
    var excludedTags: [RestrictionTag]
    var requiredRestDays: [ISOWeekday]
    var cardioMode: CardioMode
    var cardioFrequency: CardioFrequency?
    var professionalRestrictions: String
    var confirmedAt: Date

    init(id: UUID = UUID(), snapshot: ConstraintsSnapshot, confirmedAt: Date) {
        self.id = id
        monthKey = snapshot.monthKey
        rawText = snapshot.rawText
        goals = snapshot.goals
        weekdayTimeLimits = snapshot.weekdayTimeLimits
        excludedExerciseIDs = snapshot.excludedExerciseIDs
        excludedEquipmentIDs = snapshot.excludedEquipmentIDs
        excludedTags = snapshot.excludedTags
        requiredRestDays = snapshot.requiredRestDays
        cardioMode = snapshot.cardioMode
        cardioFrequency = snapshot.cardioFrequency
        professionalRestrictions = snapshot.professionalRestrictions
        self.confirmedAt = confirmedAt
    }

    var snapshot: ConstraintsSnapshot {
        ConstraintsSnapshot(
            monthKey: monthKey, rawText: rawText, goals: goals, weekdayTimeLimits: weekdayTimeLimits,
            excludedExerciseIDs: excludedExerciseIDs, excludedEquipmentIDs: excludedEquipmentIDs,
            excludedTags: excludedTags, requiredRestDays: requiredRestDays, cardioMode: cardioMode,
            cardioFrequency: cardioFrequency, professionalRestrictions: professionalRestrictions
        )
    }
}
