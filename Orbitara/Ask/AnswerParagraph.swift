import SwiftUI

/// One paragraph of an Ask answer. On the last paragraph the closing question ("Are you two
/// still in touch?") is set a touch heavier, so the reader sees there is something to answer
/// (Android: AskVisuals.splitClosingQuestion).
struct AnswerParagraph: View {
    let text: String
    let isLast: Bool

    var body: some View {
        if isLast, let parts = Self.splitClosingQuestion(text) {
            Text(parts.lead) + Text(parts.question).fontWeight(.semibold)
        } else {
            Text(text)
        }
    }

    /// ("Abhi job mat chhodiye. ", "Kya abhi kisi company se baat chal rahi hai?"), or nil when
    /// the paragraph does not end on a question.
    static func splitClosingQuestion(_ text: String) -> (lead: String, question: String)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix("?") || trimmed.hasSuffix("？") else { return nil }
        let body = trimmed.dropLast()
        let stops: Set<Character> = [".", "!", "?", "।", "\n"]
        let start = body.lastIndex(where: { stops.contains($0) }).map { body.index(after: $0) } ?? body.startIndex
        let question = String(trimmed[start...]).trimmingCharacters(in: .whitespaces)
        guard !question.isEmpty, question.count <= 240 else { return nil }
        return (String(trimmed.dropLast(question.count)), question)
    }
}
