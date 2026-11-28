import Foundation
import SwiftData
import Testing
@testable import Kitaeka

/// A fake network for one test: answers requests from `handler` and keeps what was sent. Each has its own
/// session, routed by a header, so tests running in parallel never see each other's replies. AI tests always use
/// this (SPEC §13.2).
final class FakeNetwork: @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var registry: [String: FakeNetwork] = [:]
    static let header = "X-Fake-Network"

    let id = UUID().uuidString
    var handler: ((URLRequest, Data) throws -> (Int, Data))?
    var lastRequest: URLRequest?
    var lastBody = Data()

    let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [Self.header: id]
        session = URLSession(configuration: configuration)
        Self.lock.withLock { Self.registry[id] = self }
    }

    static func find(_ id: String?) -> FakeNetwork? {
        lock.withLock { id.flatMap { registry[$0] } }
    }
}

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
            stream.close()
        }
        guard let network = FakeNetwork.find(request.value(forHTTPHeaderField: FakeNetwork.header)), let handler = network.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        network.lastRequest = request
        network.lastBody = body
        do {
            let (status, data) = try handler(request, body)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@MainActor
@Suite(.serialized)
struct OpenAIClientTests {
    private let key = "sk-test-ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    private let network = FakeNetwork()
    private var client: OpenAIClient { OpenAIClient(apiKey: key, model: "gpt-5.6-luna", session: network.session) }

    private func reply(status: String = "completed", output: String, usage: String = #"{"input_tokens": 20, "input_tokens_details": {"cached_tokens": 4}, "output_tokens": 3}"#, extra: String = "") -> Data {
        Data(#"{"status": "\#(status)", "model": "gpt-5.6-luna", "output": [{"type": "message", "content": [\#(output)]}], "usage": \#(usage)\#(extra)}"#.utf8)
    }

    private func stub(_ status: Int, _ data: Data) {
        network.handler = { _, _ in (status, data) }
    }

    @Test func requestUsesResponsesAPIWithStoreFalseAndSchema() async throws {
        stub(200, reply(output: #"{"type": "output_text", "text": "{\"ok\": true}"}"#))
        let schema = Data(#"{"type": "object", "properties": {"ok": {"type": "boolean"}}, "required": ["ok"], "additionalProperties": false}"#.utf8)
        let result = try await client.respond(OpenAIRequest(
            instructions: "Check.", input: "Hi", schema: .init(name: "check", json: schema), maxOutputTokens: 100, reasoningEffort: "low"
        ))
        #expect(result.text == #"{"ok": true}"#)
        #expect(result.usage == TokenUsage(inputTokens: 20, cachedInputTokens: 4, outputTokens: 3))

        let request = try #require(network.lastRequest)
        #expect(request.url == OpenAIClient.endpoint)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(key)")
        #expect(request.timeoutInterval == 60)
        let body = try #require(try JSONSerialization.jsonObject(with: network.lastBody) as? [String: Any])
        #expect(body["store"] as? Bool == false)
        #expect(body["model"] as? String == "gpt-5.6-luna")
        #expect(body["max_output_tokens"] as? Int == 100)
        #expect((body["reasoning"] as? [String: Any])?["effort"] as? String == "low")
        let format = try #require(((body["text"] as? [String: Any])?["format"]) as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["strict"] as? Bool == true)
        #expect(format["name"] as? String == "check")
        #expect(body["stream"] == nil)
    }

    @Test func httpErrorsAreSortedAsInSpec() async {
        let cases: [(Int, OpenAIError)] = [
            (401, .unauthorized(status: 401, message: "bad")),
            (403, .unauthorized(status: 403, message: "bad")),
            (429, .rateLimited(message: "bad")),
            (500, .server(status: 500)),
            (503, .server(status: 503)),
            (400, .http(status: 400, message: "bad")),
        ]
        for (status, expected) in cases {
            stub(status, Data(#"{"error": {"message": "bad"}}"#.utf8))
            await #expect(throws: expected) { try await client.respond(OpenAIRequest(instructions: "", input: "")) }
        }
        #expect(OpenAIError.server(status: 500).isRetryable)
        #expect(!OpenAIError.rateLimited(message: nil).isRetryable)
    }

    @Test func networkFailures() async {
        network.handler = { _, _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: OpenAIError.offline) { try await client.respond(OpenAIRequest(instructions: "", input: "")) }
        network.handler = { _, _ in throw URLError(.timedOut) }
        await #expect(throws: OpenAIError.timeout) { try await client.respond(OpenAIRequest(instructions: "", input: "")) }
    }

    @Test func incompleteRefusedAndFailedAreNotResults() async {
        stub(200, reply(status: "incomplete", output: #"{"type": "output_text", "text": "{\"ok\": tr"}"#, extra: #", "incomplete_details": {"reason": "max_output_tokens"}"#))
        await #expect(throws: OpenAIError.incomplete(reason: "max_output_tokens", usage: TokenUsage(inputTokens: 20, cachedInputTokens: 4, outputTokens: 3))) {
            try await client.respond(OpenAIRequest(instructions: "", input: ""))
        }
        stub(200, reply(output: #"{"type": "refusal", "refusal": "I can't help with that."}"#))
        await #expect(throws: OpenAIError.refused("I can't help with that.")) { try await client.respond(OpenAIRequest(instructions: "", input: "")) }
        stub(200, reply(status: "failed", output: "", extra: #", "error": {"message": "server_error"}"#))
        await #expect(throws: OpenAIError.failed("server_error")) { try await client.respond(OpenAIRequest(instructions: "", input: "")) }
        stub(200, Data("not json".utf8))
        await #expect(throws: OpenAIError.unreadable) { try await client.respond(OpenAIRequest(instructions: "", input: "")) }
    }

    /// OpenAI's 401 text quotes part of the key; neither it nor the key reaches the message.
    @Test func errorMessagesNeverContainTheKey() async {
        stub(401, Data(#"{"error": {"message": "Incorrect API key provided: sk-test-ABCD************************6789. You can find your API key at ..."}}"#.utf8))
        do {
            _ = try await client.respond(OpenAIRequest(instructions: "", input: ""))
            Issue.record("expected an error")
        } catch {
            let text = error.localizedDescription
            #expect(!text.contains(key))
            #expect(!text.contains("ABCD"))
            #expect(!text.contains("6789"))
            #expect(text.contains("sk-…"))
        }
    }

    @Test func connectionTestRecordsUsageOnly() async throws {
        let container = try Persistence.makeContainer(inMemory: true)
        stub(200, reply(output: #"{"type": "output_text", "text": "OK"}"#))
        let result = try await ConnectionTest.run(apiKey: key, model: "gpt-5.6-luna", context: container.mainContext, session: network.session)
        #expect(result.text == "OK")
        let body = try #require(try JSONSerialization.jsonObject(with: network.lastBody) as? [String: Any])
        #expect(body["store"] as? Bool == false)
        let records = try container.mainContext.fetch(FetchDescriptor<AIUsageRecord>())
        #expect(records.count == 1)
        #expect(records.first?.purpose == .connectionTest)
        #expect(records.first?.usage == TokenUsage(inputTokens: 20, cachedInputTokens: 4, outputTokens: 3))
    }

    @Test func usageTotalsAndPricing() {
        let priced = AIUsageRecord(createdAt: .now, model: "gpt-5.6-luna", purpose: .generateTemplate, usage: TokenUsage(inputTokens: 1_000_000, cachedInputTokens: 0, outputTokens: 1_000_000))
        let unpriced = AIUsageRecord(createdAt: .now, model: "other-model", purpose: .parseConstraints, usage: TokenUsage(inputTokens: 10, outputTokens: 5))
        let totals = AIUsageLog.totals([priced, unpriced])
        #expect(totals.calls == 2)
        #expect(totals.usage.totalTokens == 2_000_015)
        #expect(abs(totals.estimatedCostUSD - 1.40) < 0.000001)
        #expect(totals.unpricedCalls == 1)
    }
}

struct KeychainTests {
    private let account = "test.\(UUID().uuidString)"

    @Test func saveReadDelete() throws {
        defer { try? APIKeyStore.clear(account: account) }
        #expect(try APIKeyStore.key(account: account).get() == nil)
        try APIKeyStore.save("sk-test-first", account: account)
        try APIKeyStore.save("sk-test-second", account: account)
        #expect(try APIKeyStore.key(account: account).get() == "sk-test-second")
        try APIKeyStore.clear(account: account)
        #expect(try APIKeyStore.key(account: account).get() == nil)
        // Deleting a missing key is fine.
        try APIKeyStore.clear(account: account)
    }

    @Test func masking() {
        #expect(APIKeyStore.masked("sk-proj-abcdefghijkl1234") == "sk-…1234")
        #expect(APIKeyStore.masked("short") == "•••••")
    }
}

@MainActor
struct BackupAIUsageTests {
    @Test func usageAndModelTravelButNeverTheKey() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        try SeedImporter.importIfNeeded(into: context)
        AIUsageLog.record(TokenUsage(inputTokens: 12, outputTokens: 3), model: "gpt-5.6-luna", purpose: .connectionTest, in: context, now: Date(timeIntervalSince1970: 1_796_605_200))
        let data = try Backup.encode(Backup.make(from: context, now: .now, appearance: .system, openAIModel: "gpt-5.6-luna"))
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("sk-"))
        #expect(!text.localizedCaseInsensitiveContains("apikey"))

        let target = try Persistence.makeContainer(inMemory: true)
        let file = try Backup.read(data)
        #expect(file.settings.openAIModel == "gpt-5.6-luna")
        try Backup.replaceAll(with: file, in: target.mainContext, now: .now, currentAppearance: .system)
        #expect(try target.mainContext.fetch(FetchDescriptor<AIUsageRecord>()).map(\.usage) == [TokenUsage(inputTokens: 12, outputTokens: 3)])
    }

    @Test func filesFromBeforePhase3StillRead() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        try SeedImporter.importIfNeeded(into: container.mainContext)
        var json = try #require(try JSONSerialization.jsonObject(with: Backup.encode(Backup.make(from: container.mainContext, now: .now, appearance: .system))) as? [String: Any])
        json.removeValue(forKey: "aiUsage")
        var settings = try #require(json["settings"] as? [String: Any])
        settings.removeValue(forKey: "openAIModel")
        json["settings"] = settings
        let file = try Backup.read(JSONSerialization.data(withJSONObject: json))
        #expect(file.aiUsage == nil)
        #expect(file.settings.openAIModel == nil)
    }
}
