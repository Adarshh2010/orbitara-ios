import Foundation

/// Matches the instruction fragments rejected by the horoscope backend and Android client.
nonisolated enum ReadingText {
    private static let instructionFragments = [
        "\"text\":", "\"headline\":", "6 aspects", "150 words", "10 sentences",
        "short sentences", "at least 150", "reply with strictly",
    ]

    static func isUsable(_ text: String) -> Bool {
        let candidate = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !candidate.isEmpty && !candidate.hasPrefix("{") && !candidate.hasPrefix("```")
            && !instructionFragments.contains(where: candidate.contains)
    }

    static func optional(_ text: String) -> String {
        isUsable(text) ? text : ""
    }
}
