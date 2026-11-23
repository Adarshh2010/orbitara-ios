import Foundation

nonisolated enum JournalPagePolicy {
    enum EntryKind: String, CaseIterable, Hashable {
        case all = "All", written = "Written entries", readings = "Saved readings"
    }

    struct Filter: Hashable {
        var query = ""
        var kind = EntryKind.all

        func entries(in entries: [JournalEntry]) -> [JournalEntry] {
            let words = normalized(query).split(whereSeparator: \.isWhitespace)
            return entries.filter { entry in
                guard kind == .all || (kind == .readings) == entry.isSavedReading else { return false }
                guard !words.isEmpty else { return true }
                let text = normalized(entry.content)
                let context = normalized(entry.astrologicalContext)
                return words.allSatisfy { text.contains($0) || context.contains($0) }
            }
        }

        private func normalized(_ text: String) -> String {
            text.precomposedStringWithCanonicalMapping.lowercased()
        }
    }

    /// Keep the selected page across sync. If removed, pick the page at the closest old position.
    static func selection(_ id: String?, before: [String], after: [String]) -> String? {
        guard !after.isEmpty else { return nil }
        if let id, after.contains(id) { return id }
        let position = id.flatMap { before.firstIndex(of: $0) } ?? 0
        return after[min(position, after.count - 1)]
    }

    static func reflectionDraft(_ content: String, savedReading: Bool) -> String {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        // The server measures UTF-16. Stop on a character boundary and leave room for the question.
        var units = 0
        let sample = text.prefix { character in
            units += String(character).utf16.count
            return units <= 5_200
        }
        let words = sample.split(maxSplits: 240, whereSeparator: \.isWhitespace)
        let selected = words.count > 240 ? sample[..<words[240].startIndex] : sample
        let excerpt = selected.trimmingCharacters(in: .whitespacesAndNewlines)
        let quote = excerpt == text ? excerpt : excerpt + "…"
        if savedReading {
            return "I saved this reading:\n\n“\(quote)”\n\nHelp me reflect on it without treating it as verified facts."
        }
        return "Here is something I wrote in my journal:\n\n“\(quote)”\n\nHelp me reflect on it."
    }
}
