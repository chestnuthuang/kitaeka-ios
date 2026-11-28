import Foundation
import SwiftData

/// Tokens of one AI call, for the running total in Settings (SPEC §8.2). Never stores the prompt or the reply.
@Model
final class AIUsageRecord {
    enum Purpose: String, Codable, Sendable {
        case connectionTest, parseConstraints, generateTemplate
    }

    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var model: String
    var purpose: Purpose
    var inputTokens: Int
    var cachedInputTokens: Int
    var outputTokens: Int

    init(id: UUID = UUID(), createdAt: Date, model: String, purpose: Purpose, usage: TokenUsage) {
        self.id = id
        self.createdAt = createdAt
        self.model = model
        self.purpose = purpose
        inputTokens = usage.inputTokens
        cachedInputTokens = usage.cachedInputTokens
        outputTokens = usage.outputTokens
    }

    var usage: TokenUsage {
        TokenUsage(inputTokens: inputTokens, cachedInputTokens: cachedInputTokens, outputTokens: outputTokens)
    }

    /// nil when the model has no known price.
    var estimatedCostUSD: Double? {
        ModelPricing.table[model]?.estimatedCostUSD(usage)
    }
}

/// Every call goes through here so usage is always recorded, also for incomplete replies that still cost tokens.
@MainActor
enum AIUsageLog {
    static func record(_ usage: TokenUsage, model: String, purpose: AIUsageRecord.Purpose, in context: ModelContext, now: Date) {
        guard usage.totalTokens > 0 else { return }
        context.insert(AIUsageRecord(createdAt: now, model: model, purpose: purpose, usage: usage))
        // Best effort: a failed write must not hide the call's own result.
        try? context.save()
    }

    struct Totals: Equatable {
        var calls: Int
        var usage: TokenUsage
        /// Only calls whose model has a known price.
        var estimatedCostUSD: Double
        var unpricedCalls: Int
    }

    static func totals(_ records: [AIUsageRecord]) -> Totals {
        var totals = Totals(calls: records.count, usage: TokenUsage(), estimatedCostUSD: 0, unpricedCalls: 0)
        for record in records {
            totals.usage.inputTokens += record.inputTokens
            totals.usage.cachedInputTokens += record.cachedInputTokens
            totals.usage.outputTokens += record.outputTokens
            if let cost = record.estimatedCostUSD { totals.estimatedCostUSD += cost } else { totals.unpricedCalls += 1 }
        }
        return totals
    }
}

/// The smallest real call, to check the key, model and network (SPEC §5.6 連線測試).
@MainActor
enum ConnectionTest {
    static func run(apiKey: String, model: String, context: ModelContext, session: URLSession = .shared, now: @escaping () -> Date = Date.init) async throws -> OpenAIResult {
        let client = OpenAIClient(apiKey: apiKey, model: model, session: session)
        do {
            let result = try await client.respond(OpenAIRequest(
                instructions: "Reply with the single word OK.",
                input: "Connection test.",
                maxOutputTokens: 16,
                reasoningEffort: "none"
            ))
            AIUsageLog.record(result.usage, model: result.model, purpose: .connectionTest, in: context, now: now())
            return result
        } catch OpenAIError.incomplete(let reason, let usage) {
            AIUsageLog.record(usage ?? TokenUsage(), model: model, purpose: .connectionTest, in: context, now: now())
            throw OpenAIError.incomplete(reason: reason, usage: usage)
        }
    }
}
