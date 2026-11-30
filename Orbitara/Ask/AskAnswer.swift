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

    enum ReadingDepth: String {
        case standard, deep
    }

    let text: String
    let followUps: [String]
    let basis: Basis?
    let readingDepth: ReadingDepth?

    static func parse(_ raw: String) -> AskAnswer {
        let parts = raw.components(separatedBy: "[[ORBITARA_META]]")
        var visible = parts[0]
        var followUps: [String] = []
        var basis: Basis?
        var readingDepth: ReadingDepth?
        if parts.count > 1 {
            let payload = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```", with: "")
            // Read separately, each forgiving (as on Android): the follow-ups are the way into the
            // next question, and they were lost whenever the reading notes came back in another
            // shape (a plain string for an evidence item, or a sentence for the whole basis).
            if let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] {
                followUps = (object["followUps"] as? [Any])?.compactMap { $0 as? String } ?? []
                basis = Self.basis(object["basis"])
                readingDepth = (object["readingDepth"] as? String).flatMap(ReadingDepth.init(rawValue:))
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
        return AskAnswer(text: visible, followUps: Array(followUps.prefix(4)), basis: basis, readingDepth: readingDepth)
    }

    private static func basis(_ value: Any?) -> Basis? {
        guard let json = value as? [String: Any] else { return nil }
        let trimmed = { (key: String, object: [String: Any]) -> String? in
            guard let text = (object[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return text
        }
        let evidence = (json["evidence"] as? [Any] ?? []).compactMap { item -> Basis.Evidence? in
            guard let item = item as? [String: Any], let title = trimmed("title", item), let detail = trimmed("detail", item) else { return nil }
            return Basis.Evidence(title: title, detail: detail)
        }
        guard let label = trimmed("label", json), !evidence.isEmpty else { return nil }
        return Basis(label: label, personalised: json["personalised"] as? Bool, evidence: Array(evidence.prefix(4)),
                     limitation: trimmed("limitation", json))
    }
}
