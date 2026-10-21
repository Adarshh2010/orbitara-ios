import Foundation

/// The same visible-answer / metadata boundary as Android's AskResponseParser.
struct AskAnswer: Equatable {
    struct Basis: Decodable, Equatable {
        struct Evidence: Decodable, Equatable {
            let title: String
            let detail: String
        }
        let label: String?
        let personalised: Bool?
        let evidence: [Evidence]?
        let limitation: String?
    }
    private struct Metadata: Decodable {
        let followUps: [String]?
        let basis: Basis?
    }

    let text: String
    let followUps: [String]
    let basis: Basis?

    static func parse(_ raw: String) -> AskAnswer {
        let parts = raw.components(separatedBy: "[[ORBITARA_META]]")
        var visible = parts[0]
        var followUps: [String] = []
        var basis: Basis?
        if parts.count > 1 {
            let payload = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```", with: "")
            if let metadata = try? JSONDecoder().decode(Metadata.self, from: Data(payload.utf8)) {
                followUps = metadata.followUps ?? []
                basis = metadata.basis
            }
        } else if let start = visible.range(of: "\n[", options: .backwards) {
            // Older servers put a bare follow-up array on the last line.
            let tail = String(visible[start.lowerBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if let legacy = try? JSONDecoder().decode([String].self, from: Data(tail.utf8)) {
                followUps = legacy
                visible = String(visible[..<start.lowerBound])
            }
        }
        visible = visible.replacingOccurrences(of: #"(?i)\[\[?\s*next\s*\]\]?"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        followUps = followUps.compactMap {
            let question = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !question.isEmpty, question.count <= 140, seen.insert(question.lowercased()).inserted else { return nil }
            return question
        }
        return AskAnswer(text: visible, followUps: Array(followUps.prefix(4)), basis: basis)
    }
}
