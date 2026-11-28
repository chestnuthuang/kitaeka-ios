import Foundation
import SwiftData
import Testing
@testable import Kitaeka

@MainActor
struct OnboardingTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let defaults = UserDefaults(suiteName: "onboarding-\(UUID().uuidString)")!
    private let now = Date(timeIntervalSince1970: 1_796_605_200)

    init() throws {
        container = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: container.mainContext)
    }

    private var draft: OnboardingDraft {
        var draft = OnboardingDraft()
        draft.goals = [.strength, .habit]
        draft.experience = .intermediate
        draft.weekdays = [6, 1, 3]
        draft.minutes = 45
        draft.heightText = "172"
        draft.weightText = "68,5"
        draft.gymName = "公司附近健身房"
        draft.equipmentIDs = ["dumbbell", "bench"]
        return draft
    }

    @Test func firstRunCreatesProfileAndDefaultLocation() throws {
        try OnboardingStore.save(draft, in: context, now: now, defaults: defaults)
        let profile = try #require(try context.fetch(FetchDescriptor<UserProfile>()).first)
        #expect(profile.goals == [.strength, .habit])
        #expect(profile.experience == .intermediate)
        #expect(profile.preferredWeekdays == [1, 3, 6])
        #expect(profile.defaultMinutes == 45)
        #expect(profile.heightCm == 172)
        #expect(profile.weightKg == 68.5)
        #expect(!profile.hasHealthConcern)
        let gym = try #require(try context.fetch(FetchDescriptor<GymProfile>()).first)
        #expect(gym.isDefault)
        #expect(gym.name == "公司附近健身房")
        #expect(gym.availableEquipmentIDs == ["bench", "bodyweight", "dumbbell"])
        #expect(defaults.bool(forKey: OnboardingStore.completedKey))
    }

    @Test func runningAgainUpdatesInsteadOfDuplicating() throws {
        try OnboardingStore.save(draft, in: context, now: now, defaults: defaults)
        let profile = try #require(try context.fetch(FetchDescriptor<UserProfile>()).first)
        let gym = try #require(try context.fetch(FetchDescriptor<GymProfile>()).first)
        var again = OnboardingDraft(profile: profile, gym: gym)
        #expect(again.weekdays == [1, 3, 6])
        #expect(again.weightText == "68.5")
        again.minutes = 60
        again.hasHealthConcern = true
        again.clearanceNote = "  醫師說避免跳躍  "
        try OnboardingStore.save(again, in: context, now: now, defaults: defaults)
        #expect(try context.fetchCount(FetchDescriptor<UserProfile>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<GymProfile>()) == 1)
        #expect(profile.defaultMinutes == 60)
        #expect(profile.professionalClearanceNote == "醫師說避免跳躍")
    }

    @Test func needsAtLeastOneTrainingDay() {
        var empty = draft
        empty.weekdays = []
        #expect(!empty.isValid)
        #expect(draft.isValid)
    }

    @Test func clearanceNoteOnlyWithAConcern() throws {
        var noConcern = draft
        noConcern.clearanceNote = "leftover"
        try OnboardingStore.save(noConcern, in: context, now: now, defaults: defaults)
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).first?.professionalClearanceNote == nil)
    }
}
