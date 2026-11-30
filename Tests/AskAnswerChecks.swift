import Foundation

/// Run with scripts/check-ask-answer.sh. Exercises the production parser without a backend call.
@main
struct AskAnswerChecks {
    static func main() {
        let answer = AskAnswer.parse("First thought.[[NEXT]]Second thought.\n[[ORBITARA_META]]\n{\"followUps\":[\"When?\",\" when? \",\"\",\"What next?\"],\"basis\":{\"label\":\"Moon\",\"evidence\":[{\"title\":\"Placement\",\"detail\":\"From the chart\"}]}}")
        precondition(answer.text == "First thought.\n\nSecond thought.")
        precondition(answer.followUps == ["When?", "What next?"])
        precondition(answer.basis?.evidence?.first?.title == "Placement")

        let deep = AskAnswer.parse("A closer look.\n[[ORBITARA_META]]\n{\"readingDepth\":\"deep\"}")
        precondition(deep.text == "A closer look." && deep.readingDepth == .deep)
        precondition(AskAnswer.parse("A standard reading.\n[[ORBITARA_META]]\n{\"readingDepth\":\"standard\"}").readingDepth == .standard)
        precondition(answer.readingDepth == nil)

        let malformed = AskAnswer.parse("Keep the visible answer.\n[[ORBITARA_META]]\n{broken")
        precondition(malformed.text == "Keep the visible answer.")
        precondition(malformed.followUps.isEmpty && malformed.basis == nil)

        let legacy = AskAnswer.parse("An older answer.\n[\"Why?\",\"When?\"]")
        precondition(legacy.text == "An older answer.")
        precondition(legacy.followUps == ["Why?", "When?"])

        let markdown = AskAnswer.parse("An answer with [a link](https://example.com).")
        precondition(markdown.text.contains("[a link]"))
        precondition(AskAnswer.parse(" \n ").text.isEmpty)
        precondition(AskAnswer.parse("[[ORBITARA_META]]\n{\"followUps\":[]}").text.isEmpty)

        let questions = [String(repeating: "x", count: 141), "One?", "Two?", "Three?", "Four?", "Five?"]
        let data = try! JSONSerialization.data(withJSONObject: ["followUps": questions])
        let limited = AskAnswer.parse("Answer\n[[ORBITARA_META]]\n" + String(decoding: data, as: UTF8.self))
        precondition(limited.followUps == ["One?", "Two?", "Three?", "Four?"])
        print("Ask answer checks passed (metadata, legacy replies, malformed data, deduplication and limits).")
    }
}
