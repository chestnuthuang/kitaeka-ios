import SwiftData
import SwiftUI

/// OpenAI key, model, connection test and usage (SPEC §5.6, §8.2). Adapted from yomika-ios's APIKeySection. The
/// key lives only in the Keychain and is shown masked.
struct OpenAISection: View {
    @Environment(\.modelContext) private var context
    @AppStorage(AISettings.modelKey) private var model = AISettings.defaultModel
    @Query private var usage: [AIUsageRecord]

    @State private var savedKey: String?
    @State private var input = ""
    @State private var errorMessage: String?
    @State private var confirmingClear = false
    @State private var testState: TestState = .idle
    @State private var testTask: Task<Void, Never>?

    private enum TestState: Equatable {
        case idle, running
        case succeeded(TokenUsage)
        case failed(String)
    }

    var body: some View {
        Section {
            if let savedKey {
                LabeledContent("API key", value: APIKeyStore.masked(savedKey))
                    .monospaced()
            }
            SecureField(savedKey == nil ? "貼上 API key" : "貼上新的 key 以取代", text: $input)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .monospaced()
            if !trimmedInput.isEmpty {
                Button("儲存金鑰", action: save)
            }
            HStack {
                Text("Model")
                TextField(AISettings.defaultModel, text: $model)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Palette.textSecondary)
            }
            if savedKey != nil {
                testRow
                Button("刪除金鑰", role: .destructive) { confirmingClear = true }
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(Palette.danger)
            }
            usageRow
        } header: {
            Text("OpenAI")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("金鑰只存在這支手機的 Keychain，不會同步到 iCloud，也不會寫進匯出檔或紀錄。只有生成或調整月計畫時才會連線。")
                Link("到 OpenAI 建立 API key", destination: URL(string: "https://platform.openai.com/api-keys")!)
            }
        }
        .onAppear(perform: load)
        .onDisappear { testTask?.cancel() }
        .confirmationDialog("刪除 OpenAI API key？", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("刪除", role: .destructive, action: clear)
        } message: {
            Text("刪除後要重新貼上才能生成課表。")
        }
    }

    @ViewBuilder private var testRow: some View {
        Button {
            runTest()
        } label: {
            HStack {
                Text("測試連線")
                Spacer()
                if testState == .running { ProgressView() }
            }
        }
        .disabled(testState == .running)
        switch testState {
        case .succeeded(let usage):
            Label("連線成功・使用 \(usage.totalTokens) tokens", systemImage: "checkmark.circle")
                .foregroundStyle(Palette.primary)
        case .failed(let message):
            Text(message).foregroundStyle(Palette.danger)
        case .idle, .running:
            EmptyView()
        }
    }

    private var usageRow: some View {
        let totals = AIUsageLog.totals(usage)
        var parts = ["\(totals.calls) 次", "\(totals.usage.totalTokens.formatted()) tokens"]
        if totals.calls > 0 {
            parts.append(totals.estimatedCostUSD < 0.0001 ? "< US$0.0001" : String(format: "約 US$%.4f", totals.estimatedCostUSD))
        }
        return VStack(alignment: .leading, spacing: 2) {
            LabeledContent("累計用量", value: parts.joined(separator: "・"))
            Text(totals.unpricedCalls > 0 ? "有 \(totals.unpricedCalls) 次的 model 沒有價格資料，未計入金額。金額為估算，以 OpenAI 帳單為準。" : "金額為估算，以 OpenAI 帳單為準。")
                .textRole(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    private var trimmedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func load() {
        switch APIKeyStore.key() {
        case .success(let key):
            savedKey = key
            errorMessage = nil
        case .failure(let error):
            errorMessage = "讀取金鑰失敗：\(error)"
        }
    }

    private func save() {
        do {
            try APIKeyStore.save(trimmedInput)
            input = ""
            testState = .idle
            load()
        } catch {
            errorMessage = "儲存失敗：\(error)"
        }
    }

    private func clear() {
        do {
            try APIKeyStore.clear()
            testState = .idle
            load()
        } catch {
            errorMessage = "刪除失敗：\(error)"
        }
    }

    private func runTest() {
        guard let savedKey else { return }
        testState = .running
        let model = AISettings.model
        testTask = Task {
            do {
                let result = try await ConnectionTest.run(apiKey: savedKey, model: model, context: context)
                testState = .succeeded(result.usage)
            } catch is CancellationError {
                testState = .idle
            } catch {
                testState = .failed(error.localizedDescription)
            }
        }
    }
}
