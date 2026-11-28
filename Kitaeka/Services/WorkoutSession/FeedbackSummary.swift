import Foundation

/// Recent feedback in a line the planner can read (SPEC §8.3 step 3, §8.11). A single answer never changes the
/// plan by itself; the planner sees the tally.
enum FeedbackSummary {
    static let recentCount = 8

    /// `sessions` newest first.
    static func text(_ feedback: [Feedback?]) -> String {
        let recent = feedback.compactMap { $0 }.prefix(recentCount)
        guard !recent.isEmpty else { return "（尚無回饋紀錄）" }
        let counts = Feedback.allCases.map { kind in "\(kind.title) \(recent.filter { $0 == kind }.count)" }
        return "最近 \(recent.count) 次訓練的回饋：" + counts.joined(separator: "、")
    }
}
