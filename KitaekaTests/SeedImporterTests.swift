import Foundation
import SwiftData
import Testing
@testable import Kitaeka

@MainActor
struct SeedImporterTests {
    private func count<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }

    @Test func firstImportLoadsBundledSeed() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        #expect(try SeedImporter.importIfNeeded(into: context))
        #expect(try count(Equipment.self, in: context) == 16)
        #expect(try count(Exercise.self, in: context) == 60)
        #expect(try context.fetch(FetchDescriptor<SeedState>()).map(\.version) == [SeedImporter.loadBundled().version])
    }

    @Test func importingAgainDoesNotDuplicate() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        try SeedImporter.importIfNeeded(into: context)
        #expect(try SeedImporter.importIfNeeded(into: context) == false)
        #expect(try count(Equipment.self, in: context) == 16)
        #expect(try count(Exercise.self, in: context) == 60)
        #expect(try count(SeedState.self, in: context) == 1)
    }

    @Test func relaunchDoesNotDuplicate() throws {
        let url = URL.temporaryDirectory.appending(path: "seed-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }

        do {
            let container = try Persistence.makeContainer(url: url)
            try SeedImporter.importIfNeeded(into: container.mainContext)
        }
        // The container must outlive its context.
        let reopenedContainer = try Persistence.makeContainer(url: url)
        let reopened = reopenedContainer.mainContext
        #expect(try SeedImporter.importIfNeeded(into: reopened) == false)
        #expect(try count(Exercise.self, in: reopened) == 60)
        #expect(try count(Equipment.self, in: reopened) == 16)
    }

    @Test func newerSeedUpdatesContentButKeepsUserReview() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        var seed = try SeedImporter.loadBundled()
        try SeedImporter.importSeed(seed, into: context)

        let reviewedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let lat = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == "lat_pulldown" })).first)
        lat.reviewStatus = .reviewed
        lat.reviewedAt = reviewedAt
        lat.tagsReviewed = true
        lat.restrictionTags = [.gripRequired]
        lat.videoURL = "https://example.com/checked"
        lat.videoCheckedAt = reviewedAt
        try context.save()

        seed.equipment.seedVersion += 1
        seed.exercises.seedVersion += 1
        let index = try #require(seed.exercises.items.firstIndex { $0.id == "lat_pulldown" })
        seed.exercises.items[index].nameZh = "滑輪下拉（新）"
        seed.exercises.items[index].restrictionTags = [.gripRequired, .overhead, .shoulderLoad]
        seed.exercises.items[index].videoURL = nil
        #expect(try SeedImporter.importSeed(seed, into: context))

        #expect(lat.nameZh == "滑輪下拉（新）")
        #expect(lat.reviewStatus == .reviewed)
        #expect(lat.reviewedAt == reviewedAt)
        #expect(lat.tagsReviewed)
        #expect(lat.restrictionTags == [.gripRequired])
        #expect(lat.videoURL == "https://example.com/checked")
        #expect(try count(Exercise.self, in: context) == 60)
        #expect(try context.fetch(FetchDescriptor<SeedState>()).map(\.version) == [seed.version])
    }

    @Test func unknownVocabularyIsRejected() {
        let json = #"{"seedVersion": 1, "items": [{"id": "x", "nameZh": "x", "nameEn": "x", "category": "gadget"}]}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(SeedFile<EquipmentRecord>.self, from: Data(json.utf8))
        }
    }

    @Test func unknownEquipmentIsRejected() throws {
        var seed = try SeedImporter.loadBundled()
        seed.exercises.items[0].equipmentIDs = ["kettlebell"]
        #expect(throws: SeedError.unknownEquipment(exerciseID: seed.exercises.items[0].id, equipmentID: "kettlebell")) {
            try SeedImporter.validate(seed)
        }
    }

    @Test func duplicateIDIsRejected() throws {
        var seed = try SeedImporter.loadBundled()
        seed.exercises.items.append(seed.exercises.items[0])
        #expect(throws: SeedError.duplicateID(seed.exercises.items[0].id)) {
            try SeedImporter.validate(seed)
        }
    }
}

/// The demo seed's content against SPEC §7.
struct SeedContentTests {
    private let exercises: [ExerciseRecord]

    init() throws {
        exercises = try SeedImporter.loadBundled().exercises.items
    }

    private func exercise(_ id: String) throws -> ExerciseRecord {
        try #require(exercises.first { $0.id == id })
    }

    /// SPEC §7.1 table, value and Compendium code; nil where the spec has null.
    @Test(arguments: [
        ("treadmill_walk", [3.0, 3.8, 4.8], ["17349", "17355", "17358"]),
        ("treadmill_run", [nil, nil, nil], [nil, nil, nil]),
        ("stationary_bike", [4.0, 5.0, 6.8], ["01214", "01216", "01224"]),
        ("elliptical", [nil, 5.0, 9.0], [nil, "02048", "02049"]),
        ("rowing", [nil, 5.0, 7.3], [nil, "02071", "02070"]),
        ("jog_in_place", [nil, 4.8, nil], [nil, "12025", nil]),
    ] as [(String, [Double?], [String?])])
    func cardioMETMatchesSpec(id: String, values: [Double?], codes: [String?]) throws {
        let cardio = try exercise(id)
        #expect(cardio.category == .cardio)
        #expect(cardio.trackingMode == .time)
        #expect(cardio.movementPattern == .locomotion)
        let met = try #require(cardio.metByIntensity)
        let entries = Intensity.allCases.map { met[$0] }
        #expect(entries.map { $0?.value } == values)
        #expect(entries.map { $0?.sourceCode } == codes)
    }

    @Test func runningIsMarkedAsImpact() throws {
        #expect(try exercise("treadmill_run").restrictionTags.contains(.impact))
        #expect(try exercise("jog_in_place").restrictionTags.contains(.impact))
    }

    /// Every strength pattern can be done without machines, and patterns with a machine in the equipment list
    /// have a machine version too (SPEC §15 備用不足).
    @Test func strengthPatternsHaveAlternatives() {
        let machineIDs: Set = ["lat_pulldown_machine", "chest_press_machine", "leg_press_machine", "seated_row_machine", "shoulder_press_machine"]
        let machinePatterns: Set<MovementPattern> = [.verticalPull, .horizontalPush, .verticalPush, .squat, .horizontalPull]
        let strength = exercises.filter { $0.category == .strength }
        for pattern in Set(strength.map(\.movementPattern)) {
            let versions = strength.filter { $0.movementPattern == pattern }
            if machinePatterns.contains(pattern) {
                #expect(versions.contains { !machineIDs.isDisjoint(with: $0.equipmentIDs) }, "\(pattern) machine")
            }
            #expect(versions.contains { machineIDs.isDisjoint(with: $0.equipmentIDs) }, "\(pattern) without machine")
        }
        // The patterns step 8 needs before testing with real plans (SPEC §13.1).
        #expect(Set(strength.map(\.movementPattern)).isSuperset(of: [.core, .hinge, .squat, .horizontalPush, .verticalPush, .horizontalPull, .verticalPull]))
    }

    /// Alvin accepts the drafts (SPEC §7, 2026-11-28); videos are never invented.
    @Test func seedIsAcceptedWithoutFabricatedLinks() {
        for exercise in exercises {
            #expect(exercise.reviewStatus == .reviewed, "\(exercise.id)")
            #expect(exercise.tagsReviewed, "\(exercise.id)")
            #expect(exercise.sourceURL != nil && exercise.license != nil, "\(exercise.id)")
            #expect(exercise.videoURL == nil, "\(exercise.id)")
            #expect(!exercise.instructions.isEmpty, "\(exercise.id)")
        }
    }

    /// Every picture is bundled and fully credited under an accepted licence (SPEC §7 動作圖片).
    @Test func imagesAreBundledAndCredited() {
        let accepted: Set = ["CC0", "Public domain", "CC BY 2.0", "CC BY 3.0", "CC BY 4.0", "CC BY-SA 2.0", "CC BY-SA 3.0", "CC BY-SA 4.0"]
        let images = exercises.flatMap { exercise in exercise.images.map { (exercise.id, $0) } }
        #expect(images.count == 15)
        for (id, image) in images {
            let name = (image.file as NSString).deletingPathExtension
            let ext = (image.file as NSString).pathExtension
            #expect(Bundle.main.url(forResource: name, withExtension: ext) != nil, "\(id) \(image.file)")
            #expect(image.file.hasPrefix(id + "-"), "\(image.file)")
            #expect(accepted.contains(image.license), "\(id) \(image.license)")
            #expect(!image.author.isEmpty && image.licenseURL.hasPrefix("https://") && image.sourceURL.hasPrefix("https://commons.wikimedia.org/wiki/File:"), "\(id)")
        }
        #expect(Set(images.map(\.1.file)).count == images.count)
    }

    @Test func warmupAndCooldownAreCovered() {
        #expect(exercises.contains { $0.allowedRoles.contains(.warmup) })
        #expect(exercises.contains { $0.allowedRoles.contains(.cooldown) })
    }
}

@MainActor
struct SetLogUniquenessTests {
    @Test func savingTheSameSetTwiceKeepsOneRow() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        let session = UUID()
        let item = UUID()
        context.insert(SetLog(sessionID: session, plannedItemID: item, index: 0, actualReps: 10, status: .done, completedAt: .now))
        try context.save()
        context.insert(SetLog(sessionID: session, plannedItemID: item, index: 0, actualReps: 12, status: .done, completedAt: .now))
        try context.save()

        let logs = try context.fetch(FetchDescriptor<SetLog>())
        #expect(logs.count == 1)
        #expect(logs.first?.actualReps == 12)

        context.insert(SetLog(sessionID: session, plannedItemID: item, index: 1, status: .done, completedAt: .now))
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<SetLog>()) == 2)
    }
}
