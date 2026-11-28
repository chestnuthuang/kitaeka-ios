import Foundation

/// Tokens of one call. Kept to show running totals; the bill from OpenAI is authoritative.
struct TokenUsage: Codable, Equatable, Sendable {
    var inputTokens = 0
    var cachedInputTokens = 0
    var outputTokens = 0

    var totalTokens: Int { inputTokens + outputTokens }
}

/// USD per 1M tokens, as in yomika. An estimate only.
struct ModelPricing: Sendable {
    var input: Double
    var cachedInput: Double
    var output: Double

    static let table: [String: ModelPricing] = [
        "gpt-5.6-luna": ModelPricing(input: 0.20, cachedInput: 0.02, output: 1.20),
    ]

    func estimatedCostUSD(_ usage: TokenUsage) -> Double {
        let uncached = max(usage.inputTokens - usage.cachedInputTokens, 0)
        return (Double(uncached) * input + Double(usage.cachedInputTokens) * cachedInput + Double(usage.outputTokens) * output) / 1_000_000
    }
}

/// Non-secret AI settings (SPEC §8.2). The model is set in one place and editable in Settings.
enum AISettings {
    static let modelKey = "openAIModel"
    static let defaultModel = "gpt-5.6-luna"

    static var model: String {
        let stored = UserDefaults.standard.string(forKey: modelKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return stored.isEmpty ? defaultModel : stored
    }
}

struct OpenAIRequest: Sendable {
    /// A strict JSON Schema for `text.format` (SPEC §8.2): every field required, no extra properties.
    struct Schema: Sendable {
        var name: String
        /// The schema object, as JSON.
        var json: Data
    }

    var instructions: String
    var input: String
    var schema: Schema?
    var maxOutputTokens: Int?
    /// Set per call; the planner's value is decided after testing in Phase 3.
    var reasoningEffort: String?
}

struct OpenAIResult: Sendable {
    var text: String
    var usage: TokenUsage
    var model: String
}

/// Failures sorted as in SPEC §11. Messages never contain the key.
enum OpenAIError: LocalizedError, Equatable {
    case missingKey
    case offline
    case timeout
    case unauthorized(status: Int, message: String?)
    case rateLimited(message: String?)
    case server(status: Int)
    case http(status: Int, message: String?)
    case refused(String?)
    case incomplete(reason: String?, usage: TokenUsage?)
    case failed(String?)
    case unreadable

    var errorDescription: String? {
        switch self {
        case .missingKey: "還沒有設定 OpenAI API key。請到「設定」貼上金鑰。"
        case .offline: "沒有網路連線。連上網路後再試一次。"
        case .timeout: "連線逾時（60 秒）。可以稍後重試。"
        case .unauthorized(let status, let message): "OpenAI 不接受這把金鑰（HTTP \(status)）。請到「設定」確認金鑰正確、仍有效且有權限。\(message.map { "\n\($0)" } ?? "")"
        case .rateLimited(let message): "請求太頻繁或額度不足（HTTP 429）。請過一會兒再試，App 不會自動重試。\(message.map { "\n\($0)" } ?? "")"
        case .server(let status): "OpenAI 伺服器暫時有問題（HTTP \(status)）。可以重試。"
        case .http(let status, let message): "OpenAI 回應錯誤（HTTP \(status)）\(message.map { "：\($0)" } ?? "")"
        case .refused(let text): "模型拒絕回應\(text.map { "：\($0.prefix(120))" } ?? "")"
        case .incomplete(let reason, _): "回應不完整\(reason.map { "（\($0)）" } ?? "")，結果不採用。"
        case .failed(let message): "OpenAI 處理失敗\(message.map { "：\($0)" } ?? "")"
        case .unreadable: "看不懂 OpenAI 的回應格式。"
        }
    }

    /// Worth a manual retry (SPEC §11); 429 is left to the user's judgment.
    var isRetryable: Bool {
        switch self {
        case .offline, .timeout, .server: true
        default: false
        }
    }
}

/// Calls the OpenAI Responses API directly with the user's own key (SPEC §8.2). No SDK, no server of our own,
/// `store: false`, and nothing about the key or the prompt is logged.
struct OpenAIClient: Sendable {
    static let endpoint = URL(string: "https://api.openai.com/v1/responses")!
    static let timeout: TimeInterval = 60

    let apiKey: String
    var model: String
    var session: URLSession = .shared

    func respond(_ request: OpenAIRequest) async throws -> OpenAIResult {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: try urlRequest(request))
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .timedOut: throw OpenAIError.timeout
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                throw OpenAIError.offline
            default: throw OpenAIError.http(status: 0, message: sanitize(error.localizedDescription))
            }
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONDecoder().decode(ErrorEnvelope.self, from: data))?.error.message.map(sanitize)
            switch status {
            case 401, 403: throw OpenAIError.unauthorized(status: status, message: message)
            case 429: throw OpenAIError.rateLimited(message: message)
            case 500...599: throw OpenAIError.server(status: status)
            default: throw OpenAIError.http(status: status, message: message)
            }
        }

        guard let body = try? JSONDecoder().decode(ResponseBody.self, from: data) else { throw OpenAIError.unreadable }
        let usage = body.usage?.tokenUsage ?? TokenUsage()
        let contents = body.output?.flatMap { $0.content ?? [] } ?? []
        if let refusal = contents.first(where: { $0.type == "refusal" }) {
            throw OpenAIError.refused(refusal.refusal)
        }
        switch body.status {
        case "incomplete":
            throw OpenAIError.incomplete(reason: body.incomplete_details?.reason, usage: usage)
        case "failed", "cancelled":
            throw OpenAIError.failed(body.error?.message.map(sanitize))
        default:
            break
        }
        let text = contents.filter { $0.type == "output_text" }.compactMap(\.text).joined()
        guard !text.isEmpty else { throw OpenAIError.unreadable }
        return OpenAIResult(text: text, usage: usage, model: body.model ?? model)
    }

    func urlRequest(_ request: OpenAIRequest) throws -> URLRequest {
        var urlRequest = URLRequest(url: Self.endpoint, timeoutInterval: Self.timeout)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body(request))
        return urlRequest
    }

    func body(_ request: OpenAIRequest) throws -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "store": false,
            "instructions": request.instructions,
            "input": request.input,
        ]
        if let effort = request.reasoningEffort {
            body["reasoning"] = ["effort": effort]
        }
        if let maxOutputTokens = request.maxOutputTokens {
            body["max_output_tokens"] = maxOutputTokens
        }
        if let schema = request.schema {
            body["text"] = ["format": [
                "type": "json_schema",
                "name": schema.name,
                "strict": true,
                "schema": try JSONSerialization.jsonObject(with: schema.json),
            ]]
        }
        return body
    }

    /// OpenAI's own error text can quote part of a key; it is masked before it reaches the screen.
    func sanitize(_ message: String) -> String {
        var text = message.replacingOccurrences(of: apiKey, with: "sk-…")
        if let regex = try? NSRegularExpression(pattern: "sk-[A-Za-z0-9_\\-*]{4,}") {
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "sk-…")
        }
        return text
    }
}

private struct ErrorEnvelope: Decodable {
    struct Body: Decodable { let message: String? }
    let error: Body
}

private struct ResponseBody: Decodable {
    struct Content: Decodable {
        let type: String
        let text: String?
        let refusal: String?
    }

    struct Output: Decodable {
        let type: String
        let content: [Content]?
    }

    struct Usage: Decodable {
        struct InputDetails: Decodable { let cached_tokens: Int? }
        let input_tokens: Int?
        let input_tokens_details: InputDetails?
        let output_tokens: Int?

        var tokenUsage: TokenUsage {
            TokenUsage(inputTokens: input_tokens ?? 0, cachedInputTokens: input_tokens_details?.cached_tokens ?? 0, outputTokens: output_tokens ?? 0)
        }
    }

    struct IncompleteDetails: Decodable { let reason: String? }
    struct ErrorBody: Decodable { let message: String? }

    let status: String?
    let model: String?
    let output: [Output]?
    let usage: Usage?
    let incomplete_details: IncompleteDetails?
    let error: ErrorBody?
}
