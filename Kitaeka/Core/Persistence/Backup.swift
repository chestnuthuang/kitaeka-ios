import Foundation
import SwiftData

/// The whole backup file (SPEC §9.1). Never contains the API key.
struct BackupFile: Codable, Equatable, Sendable {
    static let currentFormatVersion = 1

    struct Settings: Codable, Equatable, Sendable {
        var appearance: Appearance
        /// Optional so files from before Phase 3 still read.
        var openAIModel: String?
    }

    var formatVersion: Int
    var exportedAt: Date
    var appVersion: String
    var seedVersion: Int
    var settings: Settings
    var profile: ProfileRecord?
    var equipment: [EquipmentRecord]
    var exercises: [ExerciseRecord]
    var gyms: [GymRecord]
    var monthlyConstraints: [ConstraintsRecord]
    var plans: [PlanRecord]
    var days: [DayRecord]
    var sessions: [SessionRecord]
    var setLogs: [SetLogRecord]
    /// Token counts only. Optional so files from before Phase 3 still read.
    var aiUsage: [AIUsageData]?
}

struct AIUsageData: Codable, Equatable, Sendable {
    var id: UUID
    var createdAt: Date
    var model: String
    var purpose: AIUsageRecord.Purpose
    var usage: TokenUsage
}

struct ProfileRecord: Codable, Equatable, Sendable {
    var id: UUID
    var heightCm: Double?
    var weightKg: Double?
    var goals: [Goal]
    var experience: Experience
    var preferredWeekdays: [ISOWeekday]
    var defaultMinutes: Int
    var hasHealthConcern: Bool
    var professionalClearanceNote: String?
    var updatedAt: Date
}

struct GymRecord: Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var availableEquipmentIDs: [String]
    var isDefault: Bool
    var createdAt: Date
}

struct ConstraintsRecord: Codable, Equatable, Sendable {
    var id: UUID
    var constraints: ConstraintsSnapshot
    var confirmedAt: Date
}

struct PlanRecord: Codable, Equatable, Sendable {
    var id: UUID
    var monthKey: String
    var version: Int
    var constraintsSnapshot: ConstraintsSnapshot?
    var policyVersion: Int
    var createdAt: Date
    var effectiveFrom: String
    var status: PlanStatus
    var isDemo: Bool
}

struct DayRecord: Codable, Equatable, Sendable {
    var id: UUID
    var planID: UUID
    var localDate: String
    var timeZoneID: String
    var dayType: DayType
    var title: String
    var timeBudgetSeconds: Int
    var items: [PlannedExercise]
}

struct SessionRecord: Codable, Equatable, Sendable {
    var id: UUID
    var workoutDayID: UUID?
    var localDate: String
    var planVersion: Int
    var startedAt: Date
    var endedAt: Date?
    var status: SessionStatus
    var gymID: UUID?
    var gymNameSnapshot: String
    var equipmentIDsSnapshot: [String]
    var activeSeconds: Int
    var elapsedSeconds: Int
    var estimatedKcal: Double?
    var weightKgSnapshot: Double?
    var feedback: Feedback?
    var itemsSnapshot: [SessionItemSnapshot]
    var timerState: TimerState?
    var segmentStartedAt: Date?
}

struct SetLogRecord: Codable, Equatable, Sendable {
    var id: UUID
    var sessionID: UUID
    var plannedItemID: UUID
    var index: Int
    var actualReps: Int?
    var actualWeightKg: Double?
    var actualDurationSeconds: Int?
    var status: SetStatus
    var completedAt: Date?
}

enum BackupError: LocalizedError, Equatable {
    case newerFormat(Int)
    case unreadable(String)
    case duplicateID(String)
    case brokenReference(String)

    var errorDescription: String? {
        switch self {
        case .newerFormat(let version): "這份備份來自較新版的 App（格式 \(version)），請先更新 App。"
        case .unreadable(let detail): "無法讀取備份檔：\(detail)"
        case .duplicateID(let detail): "備份檔有重複的資料：\(detail)"
        case .brokenReference(let detail): "備份檔的資料關聯不完整：\(detail)"
        }
    }
}

/// Export and whole-replace import (SPEC §9.1). Import validates everything first, keeps a copy of the current
/// data, then replaces it in one save; any failure leaves the current data as it was.
@MainActor
enum Backup {
    static let lastExportKey = "lastExportAt"

    /// Kept just before each import, in case the imported file was the wrong one.
    static var safetyCopyURL: URL {
        URL.documentsDirectory.appending(path: "匯入前的自動備份.json")
    }

    struct Summary: Equatable, Sendable {
        var firstDate: String?
        var lastDate: String?
        var plans: Int
        var sessions: Int
    }

    // MARK: Export

    static func make(from context: ModelContext, now: Date, appearance: Appearance, openAIModel: String? = nil) throws -> BackupFile {
        BackupFile(
            formatVersion: BackupFile.currentFormatVersion,
            exportedAt: now,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
            seedVersion: try context.fetch(FetchDescriptor<SeedState>()).first?.version ?? 0,
            settings: .init(appearance: appearance, openAIModel: openAIModel),
            profile: try context.fetch(FetchDescriptor<UserProfile>()).first.map {
                ProfileRecord(
                    id: $0.id, heightCm: $0.heightCm, weightKg: $0.weightKg, goals: $0.goals, experience: $0.experience,
                    preferredWeekdays: $0.preferredWeekdays, defaultMinutes: $0.defaultMinutes,
                    hasHealthConcern: $0.hasHealthConcern, professionalClearanceNote: $0.professionalClearanceNote, updatedAt: $0.updatedAt
                )
            },
            equipment: try context.fetch(FetchDescriptor<Equipment>(sortBy: [SortDescriptor(\.id)])).map(\.record),
            exercises: try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.id)])).map(\.record),
            // Ties broken by ID so the same data always exports to the same file.
            gyms: try context.fetch(FetchDescriptor<GymProfile>()).sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }.map {
                GymRecord(id: $0.id, name: $0.name, availableEquipmentIDs: $0.availableEquipmentIDs, isDefault: $0.isDefault, createdAt: $0.createdAt)
            },
            monthlyConstraints: try context.fetch(FetchDescriptor<MonthlyConstraints>()).sorted { ($0.confirmedAt, $0.id.uuidString) < ($1.confirmedAt, $1.id.uuidString) }.map {
                ConstraintsRecord(id: $0.id, constraints: $0.snapshot, confirmedAt: $0.confirmedAt)
            },
            plans: try context.fetch(FetchDescriptor<WorkoutPlan>()).sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }.map {
                PlanRecord(
                    id: $0.id, monthKey: $0.monthKey, version: $0.version, constraintsSnapshot: $0.constraintsSnapshot,
                    policyVersion: $0.policyVersion, createdAt: $0.createdAt, effectiveFrom: $0.effectiveFrom, status: $0.status, isDemo: $0.isDemo
                )
            },
            days: try context.fetch(FetchDescriptor<WorkoutDay>()).sorted { ($0.localDate, $0.id.uuidString) < ($1.localDate, $1.id.uuidString) }.map {
                DayRecord(
                    id: $0.id, planID: $0.planID, localDate: $0.localDate, timeZoneID: $0.timeZoneID, dayType: $0.dayType,
                    title: $0.title, timeBudgetSeconds: $0.timeBudgetSeconds, items: $0.items
                )
            },
            sessions: try context.fetch(FetchDescriptor<WorkoutSession>()).sorted { ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString) }.map {
                SessionRecord(
                    id: $0.id, workoutDayID: $0.workoutDayID, localDate: $0.localDate, planVersion: $0.planVersion,
                    startedAt: $0.startedAt, endedAt: $0.endedAt, status: $0.status, gymID: $0.gymID,
                    gymNameSnapshot: $0.gymNameSnapshot, equipmentIDsSnapshot: $0.equipmentIDsSnapshot,
                    activeSeconds: $0.activeSeconds, elapsedSeconds: $0.elapsedSeconds, estimatedKcal: $0.estimatedKcal,
                    weightKgSnapshot: $0.weightKgSnapshot, feedback: $0.feedback, itemsSnapshot: $0.itemsSnapshot,
                    timerState: $0.timerState, segmentStartedAt: $0.segmentStartedAt
                )
            },
            setLogs: try context.fetch(FetchDescriptor<SetLog>()).sorted { ($0.sessionID.uuidString, $0.plannedItemID.uuidString, $0.index) < ($1.sessionID.uuidString, $1.plannedItemID.uuidString, $1.index) }.map {
                SetLogRecord(
                    id: $0.id, sessionID: $0.sessionID, plannedItemID: $0.plannedItemID, index: $0.index,
                    actualReps: $0.actualReps, actualWeightKg: $0.actualWeightKg, actualDurationSeconds: $0.actualDurationSeconds,
                    status: $0.status, completedAt: $0.completedAt
                )
            },
            aiUsage: try context.fetch(FetchDescriptor<AIUsageRecord>()).sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }.map {
                AIUsageData(id: $0.id, createdAt: $0.createdAt, model: $0.model, purpose: $0.purpose, usage: $0.usage)
            }
        )
    }

    nonisolated static func encode(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(dateStyle))
        }
        return try encoder.encode(file)
    }

    /// UTC with milliseconds, e.g. 2026-12-07T01:00:00.123Z.
    nonisolated private static var dateStyle: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    }

    /// `Kitaeka-backup-YYYYMMDD-HHmm.json`
    nonisolated static func fileName(at date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "Kitaeka-backup-%04d%02d%02d-%02d%02d.json", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!)
    }

    // MARK: Import

    /// Decodes and checks a backup without touching any data.
    nonisolated static func read(_ data: Data) throws -> BackupFile {
        struct Header: Decodable { var formatVersion: Int }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(string, strategy: dateStyle) { return date }
            if let date = try? Date(string, strategy: .iso8601) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid date \(string)"))
        }
        let version: Int
        do {
            version = try decoder.decode(Header.self, from: data).formatVersion
        } catch {
            throw BackupError.unreadable("不是 Kitaeka 的備份檔")
        }
        guard version <= BackupFile.currentFormatVersion else { throw BackupError.newerFormat(version) }
        // Older formats would be upgraded here once there are any.
        let file: BackupFile
        do {
            file = try decoder.decode(BackupFile.self, from: data)
        } catch let error as DecodingError {
            throw BackupError.unreadable(describe(error))
        }
        try validate(file)
        return file
    }

    nonisolated static func validate(_ file: BackupFile) throws {
        try unique(file.equipment.map(\.id), "器材")
        try unique(file.exercises.map(\.id), "動作")
        try unique(file.gyms.map(\.id.uuidString), "地點")
        try unique(file.monthlyConstraints.map(\.id.uuidString), "每月限制")
        try unique(file.plans.map(\.id.uuidString), "計畫")
        try unique(file.days.map(\.id.uuidString), "課表日")
        try unique(file.sessions.map(\.id.uuidString), "訓練")
        try unique(file.setLogs.map(\.id.uuidString), "組數紀錄")
        try unique((file.aiUsage ?? []).map(\.id.uuidString), "AI 用量")
        try unique(file.setLogs.map { "\($0.sessionID)/\($0.plannedItemID)/\($0.index)" }, "同一組的紀錄")
        try unique(file.sessions.compactMap(\.workoutDayID).map(\.uuidString), "同一天的訓練")

        let equipment = Set(file.equipment.map(\.id))
        let exercises = Set(file.exercises.map(\.id))
        let plans = Set(file.plans.map(\.id))
        let days = Set(file.days.map(\.id))
        for exercise in file.exercises {
            for id in exercise.equipmentIDs where !equipment.contains(id) { throw BackupError.brokenReference("動作 \(exercise.id) 的器材 \(id)") }
        }
        for gym in file.gyms {
            for id in gym.availableEquipmentIDs where !equipment.contains(id) { throw BackupError.brokenReference("地點 \(gym.name) 的器材 \(id)") }
        }
        for day in file.days {
            guard plans.contains(day.planID) else { throw BackupError.brokenReference("\(day.localDate) 的計畫") }
            guard LocalDate(day.localDate) != nil else { throw BackupError.unreadable("日期 \(day.localDate)") }
            for item in day.items {
                for id in [item.exerciseID] + item.alternativeExerciseIDs where !exercises.contains(id) {
                    throw BackupError.brokenReference("\(day.localDate) 的動作 \(id)")
                }
            }
        }
        var itemsBySession: [UUID: Set<UUID>] = [:]
        for session in file.sessions {
            if let dayID = session.workoutDayID, !days.contains(dayID) { throw BackupError.brokenReference("\(session.localDate) 的訓練對應的課表日") }
            itemsBySession[session.id] = Set(session.itemsSnapshot.map(\.plannedItemID))
        }
        for log in file.setLogs {
            guard let items = itemsBySession[log.sessionID] else { throw BackupError.brokenReference("組數紀錄對應的訓練") }
            guard items.contains(log.plannedItemID) else { throw BackupError.brokenReference("組數紀錄對應的動作") }
        }
    }

    nonisolated static func summary(_ file: BackupFile) -> Summary {
        let dates = (file.days.map(\.localDate) + file.sessions.map(\.localDate)).sorted()
        return Summary(firstDate: dates.first, lastDate: dates.last, plans: file.plans.count, sessions: file.sessions.count)
    }

    /// Replaces all data with the backup. The current data is written to `safetyCopyURL` first; if anything fails
    /// the context is rolled back and nothing changes.
    static func replaceAll(with file: BackupFile, in context: ModelContext, now: Date, currentAppearance: Appearance, currentModel: String? = nil) throws {
        try validate(file)
        let current = try make(from: context, now: now, appearance: currentAppearance, openAIModel: currentModel)
        try encode(current).write(to: safetyCopyURL, options: .atomic)

        do {
            try deleteAll(in: context)
            insert(file, into: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Clears everything stored in SwiftData (SPEC §5.6 清除本機資料).
    static func deleteAll(in context: ModelContext) throws {
        try context.fetch(FetchDescriptor<SetLog>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<WorkoutSession>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<WorkoutDay>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<WorkoutPlan>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<MonthlyConstraints>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<GymProfile>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<UserProfile>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Exercise>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Equipment>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<SeedState>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<AIUsageRecord>()).forEach(context.delete)
    }

    private static func insert(_ file: BackupFile, into context: ModelContext) {
        // The backup's seed version, so a newer bundled seed still updates content on the next launch.
        context.insert(SeedState(version: file.seedVersion, importedAt: file.exportedAt))
        file.equipment.forEach { context.insert(Equipment($0)) }
        file.exercises.forEach { context.insert(Exercise($0)) }
        if let profile = file.profile {
            context.insert(UserProfile(
                id: profile.id, heightCm: profile.heightCm, weightKg: profile.weightKg, goals: profile.goals,
                experience: profile.experience, preferredWeekdays: profile.preferredWeekdays, defaultMinutes: profile.defaultMinutes,
                hasHealthConcern: profile.hasHealthConcern, professionalClearanceNote: profile.professionalClearanceNote, updatedAt: profile.updatedAt
            ))
        }
        for gym in file.gyms {
            context.insert(GymProfile(id: gym.id, name: gym.name, availableEquipmentIDs: gym.availableEquipmentIDs, isDefault: gym.isDefault, createdAt: gym.createdAt))
        }
        for record in file.monthlyConstraints {
            context.insert(MonthlyConstraints(id: record.id, snapshot: record.constraints, confirmedAt: record.confirmedAt))
        }
        for plan in file.plans {
            context.insert(WorkoutPlan(
                id: plan.id, monthKey: plan.monthKey, version: plan.version, constraintsSnapshot: plan.constraintsSnapshot,
                policyVersion: plan.policyVersion, createdAt: plan.createdAt, effectiveFrom: plan.effectiveFrom,
                status: plan.status, isDemo: plan.isDemo
            ))
        }
        for day in file.days {
            context.insert(WorkoutDay(
                id: day.id, planID: day.planID, localDate: day.localDate, timeZoneID: day.timeZoneID, dayType: day.dayType,
                title: day.title, timeBudgetSeconds: day.timeBudgetSeconds, items: day.items
            ))
        }
        for record in file.sessions {
            let session = WorkoutSession(
                id: record.id, workoutDayID: record.workoutDayID, localDate: record.localDate, planVersion: record.planVersion,
                startedAt: record.startedAt, status: record.status, gymID: record.gymID, gymNameSnapshot: record.gymNameSnapshot,
                equipmentIDs: record.equipmentIDsSnapshot, weightKgSnapshot: record.weightKgSnapshot, itemsSnapshot: record.itemsSnapshot
            )
            session.endedAt = record.endedAt
            session.activeSeconds = record.activeSeconds
            session.elapsedSeconds = record.elapsedSeconds
            session.estimatedKcal = record.estimatedKcal
            session.feedback = record.feedback
            session.timerState = record.timerState
            session.segmentStartedAt = record.segmentStartedAt
            context.insert(session)
        }
        for usage in file.aiUsage ?? [] {
            context.insert(AIUsageRecord(id: usage.id, createdAt: usage.createdAt, model: usage.model, purpose: usage.purpose, usage: usage.usage))
        }
        for log in file.setLogs {
            context.insert(SetLog(
                id: log.id, sessionID: log.sessionID, plannedItemID: log.plannedItemID, index: log.index,
                actualReps: log.actualReps, actualWeightKg: log.actualWeightKg, actualDurationSeconds: log.actualDurationSeconds,
                status: log.status, completedAt: log.completedAt
            ))
        }
    }

    nonisolated private static func unique(_ ids: [String], _ what: String) throws {
        var seen = Set<String>()
        for id in ids where !seen.insert(id).inserted {
            throw BackupError.duplicateID("\(what) \(id)")
        }
    }

    nonisolated private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, let context): "缺少欄位 \((context.codingPath + [key]).map(\.stringValue).joined(separator: "."))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            "欄位 \(context.codingPath.map(\.stringValue).joined(separator: ".")) 不正確"
        @unknown default: "格式不正確"
        }
    }
}
