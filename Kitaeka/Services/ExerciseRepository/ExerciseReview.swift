import Foundation

/// The five checks before an exercise may enter AI plans (SPEC §7 檢核門檻). Review by the product owner for
/// personal use; not a professional safety certification.
enum ExerciseReview {
    enum Check: Int, CaseIterable, Identifiable, Sendable {
        case basics, text, tags, source, video

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .basics: "名稱、器材、肌群、動作模式正確"
            case .text: "繁中步驟與注意事項完整"
            case .tags: "限制標籤已逐一判斷（沒有勾的代表確認沒有）"
            case .source: "來源與授權已記錄"
            case .video: "影片（若有）實際看過且連結有效"
            }
        }
    }

    /// What the user has confirmed by hand on the review screen; the rest is read from the data.
    struct Confirmation: Equatable, Sendable {
        var basics = false
        var text = false
    }

    static func isSatisfied(_ check: Check, _ exercise: ExerciseRecord, confirmation: Confirmation) -> Bool {
        switch check {
        case .basics:
            return confirmation.basics
        case .text:
            return confirmation.text && hasText(exercise.instructions) && hasText(exercise.cautions)
        case .tags:
            return exercise.tagsReviewed
        case .source:
            return hasText(exercise.sourceURL) && hasText(exercise.license)
        case .video:
            guard hasText(exercise.videoURL) else { return true }
            return exercise.videoCheckedAt != nil && isValidVideoURL(exercise.videoURL)
        }
    }

    static func canMarkReviewed(_ exercise: ExerciseRecord, confirmation: Confirmation) -> Bool {
        Check.allCases.allSatisfy { isSatisfied($0, exercise, confirmation: confirmation) }
    }

    /// Only https links are accepted; whether the video is right is the user's call after watching it.
    static func isValidVideoURL(_ text: String?) -> Bool {
        guard let text = text?.trimmingCharacters(in: .whitespaces), let url = URL(string: text) else { return false }
        return url.scheme == "https" && url.host != nil
    }

    /// An unverified search link for when there is no checked video (SPEC §5.4).
    static func youTubeSearchURL(for exercise: ExerciseRecord) -> URL? {
        var components = URLComponents(string: "https://www.youtube.com/results")
        components?.queryItems = [URLQueryItem(name: "search_query", value: "\(exercise.nameEn) form")]
        return components?.url
    }

    private static func hasText(_ text: String?) -> Bool {
        !(text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    private static func hasText(_ lines: [String]) -> Bool {
        lines.contains { hasText($0) }
    }
}
