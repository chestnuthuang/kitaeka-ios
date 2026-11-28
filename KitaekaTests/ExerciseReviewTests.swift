import Foundation
import SwiftData
import Testing
@testable import Kitaeka

struct ExerciseReviewTests {
    private let seed = try! SeedImporter.loadBundled().exercises.items
    private let confirmed = ExerciseReview.Confirmation(basics: true, text: true)

    /// A seed exercise with every data requirement met.
    private var ready: ExerciseRecord {
        var record = seed.first { $0.id == "chest_press" }!
        record.tagsReviewed = true
        record.sourceURL = "自行撰寫"
        record.license = "自有"
        return record
    }

    @Test func allFiveChecksAreNeeded() {
        #expect(ExerciseReview.canMarkReviewed(ready, confirmation: confirmed))
        #expect(!ExerciseReview.canMarkReviewed(ready, confirmation: .init(basics: false, text: true)))
        #expect(!ExerciseReview.canMarkReviewed(ready, confirmation: .init(basics: true, text: false)))

        var untagged = ready
        untagged.tagsReviewed = false
        #expect(!ExerciseReview.canMarkReviewed(untagged, confirmation: confirmed))

        var noLicense = ready
        noLicense.license = "  "
        #expect(!ExerciseReview.canMarkReviewed(noLicense, confirmation: confirmed))

        var noSteps = ready
        noSteps.instructions = []
        #expect(!ExerciseReview.canMarkReviewed(noSteps, confirmation: confirmed))
    }

    @Test func emptyTagsCountOnceJudged() {
        var none = ready
        none.restrictionTags = []
        #expect(ExerciseReview.canMarkReviewed(none, confirmation: confirmed))
    }

    @Test func videoMustBeWatchedAndHttps() {
        var video = ready
        video.videoURL = "https://www.youtube.com/watch?v=example"
        #expect(!ExerciseReview.canMarkReviewed(video, confirmation: confirmed))
        video.videoCheckedAt = .now
        #expect(ExerciseReview.canMarkReviewed(video, confirmation: confirmed))
        video.videoURL = "http://example.com/video"
        #expect(!ExerciseReview.canMarkReviewed(video, confirmation: confirmed))
    }

    @Test func searchLinkIsBuiltNotStored() {
        let url = ExerciseReview.youTubeSearchURL(for: ready)
        #expect(url?.host == "www.youtube.com")
        #expect(url?.query?.contains("Chest%20Press") == true)
        #expect(ready.videoURL == nil)
    }
}

@MainActor
struct UserEditedSeedTests {
    @Test func newerSeedKeepsEditedTextAndReview() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        var seed = try SeedImporter.loadBundled()
        try SeedImporter.importSeed(seed, into: context)

        let press = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == "chest_press" })).first)
        press.instructions = ["我的步驟"]
        press.sourceURL = "自行撰寫"
        press.license = "自有"
        press.userEdited = true
        let squat = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == "bodyweight_squat" })).first)
        try context.save()

        seed.equipment.seedVersion += 1
        seed.exercises.seedVersion += 1
        for index in seed.exercises.items.indices {
            seed.exercises.items[index].instructions = ["新版步驟"]
            seed.exercises.items[index].license = "CC BY-SA 4.0"
        }
        try SeedImporter.importSeed(seed, into: context)

        #expect(press.instructions == ["我的步驟"])
        #expect(press.license == "自有")
        #expect(squat.instructions == ["新版步驟"])
        #expect(squat.license == "CC BY-SA 4.0")
    }

    /// Exercises the user never touched take the seed's review state; ones they changed keep theirs.
    @Test func untouchedExercisesFollowSeedReview() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        var seed = try SeedImporter.loadBundled()
        let accepted = seed
        seed.exercises.items = PlanFixtures.unreviewed
        seed.equipment.seedVersion -= 1
        seed.exercises.seedVersion -= 1
        try SeedImporter.importSeed(seed, into: context)

        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0) })
        exercises["push_up"]!.reviewStatus = .rejected
        exercises["plank"]!.userEdited = true
        try context.save()

        try SeedImporter.importSeed(accepted, into: context)
        #expect(exercises["chest_press"]!.reviewStatus == .reviewed)
        #expect(exercises["chest_press"]!.tagsReviewed)
        #expect(exercises["push_up"]!.reviewStatus == .rejected)
        #expect(exercises["plank"]!.reviewStatus == .unverified)
    }

    @Test func editedFlagTravelsInBackups() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        try SeedImporter.importIfNeeded(into: context)
        let press = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == "chest_press" })).first)
        press.userEdited = true
        press.reviewStatus = .reviewed
        try context.save()

        let file = try Backup.read(Backup.encode(Backup.make(from: context, now: .now, appearance: .system)))
        let target = try Persistence.makeContainer(inMemory: true)
        try Backup.replaceAll(with: file, in: target.mainContext, now: .now, currentAppearance: .system)
        let restored = try #require(try target.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == "chest_press" })).first)
        #expect(restored.userEdited)
        #expect(restored.reviewStatus == .reviewed)
    }
}
