import Foundation

nonisolated enum ShareCardKind: String, Codable, Sendable { case reading = "READING", day = "DAY", streak = "STREAK", synastry = "SYNASTRY", tarot = "TAROT", journal = "JOURNAL", birthMoon = "BIRTH_MOON", twoMoons = "TWO_MOONS" }
nonisolated struct ShareCardInput: Codable, Equatable, Sendable {
    let kind: ShareCardKind
    var name = "", partner = "", sign = "", partnerSign = "", title = "", body = "", date = ""
    var provenance: [String] = [], embrace: [String] = [], release: [String] = []
    var current = 0, longest = 0, userDay = 0, userMonth = 0, partnerDay = 0, partnerMonth = 0
    var cardId = ""
    var colour = "", focus = "", dayKey = ""
    /// Degrees past new, one per Moon. Drawn on the phone only, so it stays out of the shared policy's JSON.
    var moonAngles: [Double] = []

    private enum CodingKeys: String, CodingKey {
        case kind, name, partner, sign, partnerSign, title, body, date, provenance, embrace, release, current, longest
        case userDay, userMonth, partnerDay, partnerMonth, cardId, colour, focus, dayKey
    }

    var isMoon: Bool { kind == .birthMoon || kind == .twoMoons }

    /// The Moon cards: one or two real Moons, and names only when the sender chooses to show them.
    func moonSpec(includeNames: Bool) -> ShareCardSpec {
        ShareCardSpec(kind: kind, label: "", eyebrow: kind == .birthMoon ? "The Moon when I was born" : "The Moons we were born under",
            headline: kind == .birthMoon ? title : includeNames ? name : "Me", body: kind == .birthMoon ? "\(current)% lit" : title,
            footer: "See yours in Orbitara", plate: "", accent: "gold",
            provenance: kind == .birthMoon ? [] : [includeNames ? partner : "You", body], embrace: [], release: [], metrics: [], score: nil,
            current: current, longest: 0, numeral: "", arcana: "", secondaryPlate: "", picks: nil, dayFocus: nil, moonAngles: moonAngles)
    }
}
nonisolated struct ShareCardSpec: Decodable, Sendable {
    struct Metric: Decodable, Sendable { let label: String; let value: Int }
    let kind: ShareCardKind
    let label: String, eyebrow: String, headline: String, body: String, footer: String, plate: String, accent: String
    let provenance: [String], embrace: [String], release: [String], metrics: [Metric]
    let score: Int?, current: Int, longest: Int, numeral: String, arcana: String, secondaryPlate: String
    let picks: [DailyReadingViewData.Pick]?
    let dayFocus: String?
    let moonAngles: [Double]?
}
nonisolated struct ShareImageOptions: Equatable, Sendable {
    var night = true, post = false, includeNames = false, showDate = false
    var words = ""
}
