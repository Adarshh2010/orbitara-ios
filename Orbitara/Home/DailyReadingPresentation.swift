import Foundation

/// Transport values from the shared Today rules; no native copy of the weekday traditions.
nonisolated struct DailyReadingViewData: Decodable, Sendable {
    struct Explanation: Decodable, Identifiable, Sendable {
        let title: String
        let body: String
        var id: String { title }
    }
    struct Pick: Decodable, Identifiable, Sendable {
        let label: String
        let value: String
        let explanation: Explanation?
        var id: String { label }
    }
    let shortReading: Bool
    let picks: [Pick]
}
