import Foundation

nonisolated enum ShareCardKind: String, Codable, Sendable { case reading = "READING", day = "DAY", streak = "STREAK", synastry = "SYNASTRY", tarot = "TAROT", journal = "JOURNAL" }
nonisolated struct ShareCardInput: Codable, Equatable, Sendable {
    let kind: ShareCardKind
    var name = "", partner = "", sign = "", partnerSign = "", title = "", body = "", date = ""
    var provenance: [String] = [], embrace: [String] = [], release: [String] = []
    var current = 0, longest = 0, userDay = 0, userMonth = 0, partnerDay = 0, partnerMonth = 0
    var cardId = ""
    var colour = "", focus = "", dayKey = ""
}
nonisolated struct ShareCardSpec: Decodable, Sendable {
    struct Metric: Decodable, Sendable { let label: String; let value: Int }
    let kind: ShareCardKind
    let label: String, eyebrow: String, headline: String, body: String, footer: String, plate: String, accent: String
    let provenance: [String], embrace: [String], release: [String], metrics: [Metric]
    let score: Int?, current: Int, longest: Int, numeral: String, arcana: String, secondaryPlate: String
    let picks: [DailyReadingViewData.Pick]?
    let dayFocus: String?
}
nonisolated struct ShareImageOptions: Equatable, Sendable {
    var night = true, post = false, includeNames = false, showDate = false
    var words = ""
}
