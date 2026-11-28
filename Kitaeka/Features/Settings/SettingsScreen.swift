import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system
    @AppStorage(Backup.lastExportKey) private var lastExportAt: Double = 0

    @State private var confirmingExport = false
    @State private var exportDocument: JSONDocument?
    @State private var choosingImport = false
    @State private var pendingImport: BackupFile?
    @State private var confirmingClear = false
    @State private var confirmingClearAgain = false
    @State private var message: String?
    @State private var redoingOnboarding = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("外觀", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("外觀")
                } footer: {
                    Text("跟隨系統時，依 iPhone 的淺色／深色設定切換。")
                }
                ProfileSection()
                OpenAISection()
                Section {
                    NavigationLink {
                        GymListScreen()
                    } label: {
                        Label("訓練地點與器材", systemImage: "mappin.and.ellipse")
                    }
                }
                backupSection
                Section {
                    NavigationLink("安全須知") {
                        ScrollView { SafetyNotice().padding(Metrics.screenPadding) }
                            .background(Palette.background)
                            .navigationTitle("安全須知")
                    }
                    Button("重新進行首次設定") { redoingOnboarding = true }
                }
                Section {
                    Button("清除本機資料", role: .destructive) { confirmingClear = true }
                } footer: {
                    Text("刪除所有課表、紀錄、地點與 API key。建議先匯出備份。")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .confirmationDialog("匯出資料", isPresented: $confirmingExport, titleVisibility: .visible) {
            Button("匯出") { prepareExport() }
        } message: {
            Text("備份檔含你的訓練紀錄與身體資料（不含 API key），請自行保管，不要傳給他人。")
        }
        .fullScreenCover(isPresented: $redoingOnboarding) {
            OnboardingFlow { redoingOnboarding = false }
                .appAppearance()
        }
        .fileExporter(
            isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
            document: exportDocument,
            contentType: .json,
            defaultFilename: Backup.fileName(at: .now)
        ) { result in
            switch result {
            case .success:
                lastExportAt = Date.now.timeIntervalSince1970
                message = "已匯出。"
            case .failure(let error):
                message = "匯出失敗：\(error.localizedDescription)"
            }
        }
        .fileImporter(isPresented: $choosingImport, allowedContentTypes: [.json]) { result in
            readImport(result)
        }
        .confirmationDialog("取代目前所有資料？", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), titleVisibility: .visible) {
            Button("取代", role: .destructive) { performImport() }
        } message: {
            if let file = pendingImport { Text(importSummary(file)) }
        }
        .confirmationDialog("清除本機資料？", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) { confirmingClearAgain = true }
        } message: {
            Text("會刪除所有課表、訓練紀錄、地點、設定與 OpenAI API key。")
        }
        .alert("確定要清除嗎？", isPresented: $confirmingClearAgain) {
            Button("清除", role: .destructive, action: clearAll)
            Button("取消", role: .cancel) {}
        } message: {
            Text("清除後無法復原。若還沒匯出，請先取消並匯出備份。")
        }
        .alert("資料", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") {}
        } message: {
            Text(message ?? "")
        }
    }

    private var backupSection: some View {
        Section {
            Button("匯出資料") { confirmingExport = true }
            Button("匯入資料") { choosingImport = true }
        } header: {
            Text("資料備份")
        } footer: {
            Text("上次匯出：\(lastExportText)・不含 API key。換手機或重裝前請先匯出；匯入會整份取代目前資料。")
        }
    }

    private var lastExportText: String {
        lastExportAt == 0 ? "尚未匯出" : Date(timeIntervalSince1970: lastExportAt).formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: Actions

    private func prepareExport() {
        do {
            exportDocument = JSONDocument(data: try Backup.encode(Backup.make(from: context, now: .now, appearance: appearance, openAIModel: AISettings.model)))
        } catch {
            message = "匯出失敗：\(error.localizedDescription)"
        }
    }

    private func readImport(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            pendingImport = try Backup.read(Data(contentsOf: url))
        } catch {
            message = error.localizedDescription
        }
    }

    private func importSummary(_ file: BackupFile) -> String {
        let summary = Backup.summary(file)
        let range = summary.firstDate.map { "\($0)～\(summary.lastDate ?? $0)" } ?? "沒有日期資料"
        return "備份內容：\(range)，\(summary.plans) 份計畫、\(summary.sessions) 次訓練。\n取代前會自動在本機保留一份目前的資料。"
    }

    private func performImport() {
        guard let file = pendingImport else { return }
        pendingImport = nil
        do {
            try Backup.replaceAll(with: file, in: context, now: .now, currentAppearance: appearance, currentModel: AISettings.model)
            appearance = file.settings.appearance
            if let model = file.settings.openAIModel {
                UserDefaults.standard.set(model, forKey: AISettings.modelKey)
            }
            // A newer bundled seed updates exercise content without touching the imported records.
            try SeedImporter.importIfNeeded(into: context)
            message = "已匯入。"
        } catch {
            message = "匯入失敗，原本的資料沒有改變：\(error.localizedDescription)"
        }
    }

    /// Everything, including the Keychain key (SPEC §5.6).
    private func clearAll() {
        do {
            try Backup.deleteAll(in: context)
            try context.save()
            try APIKeyStore.clear()
            try SeedImporter.importIfNeeded(into: context)
            for key in [Appearance.storageKey, Backup.lastExportKey, TodayLocationStore.key, AISettings.modelKey, OnboardingStore.completedKey] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            message = "已清除本機資料。"
        } catch {
            context.rollback()
            message = "清除失敗：\(error.localizedDescription)"
        }
    }
}

/// A JSON file for `fileExporter`.
struct JSONDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#Preview {
    SettingsScreen()
        .modelContainer(try! Persistence.makeContainer(inMemory: true))
}
