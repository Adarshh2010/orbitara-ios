import Foundation

/// Immutable text/facts from shared Kotlin, never a server-written or locally invented reading.
nonisolated struct ChartSnapshot: Codable, Equatable, Sendable {
    struct Calculation: Codable, Equatable, Sendable {
        let origin: String
        let calculatedAtMs: Int64
        let referenceFrame: String
        let engineVersion: String

        var calculatedAt: Date? {
            guard (1...253_402_300_799_999).contains(calculatedAtMs) else { return nil }
            return Date(timeIntervalSince1970: Double(calculatedAtMs) / 1000)
        }
    }
    struct HouseSummary: Codable, Equatable, Sendable {
        let sanskrit: String
        let title: String
        let summary: String
        let themes: [String]
    }
    struct Insight: Codable, Equatable, Sendable {
        let prediction: String
        let strengths: String
        let work: String
        let caution: String
        let advice: String
    }
    struct Planet: Codable, Equatable, Sendable, Identifiable {
        var id: String { name }
        let name: String
        let sign: String
        let longitude: Double
        let retrograde: Bool
        let house: Int?
        let degree: String?
        let dignity: String?
        let motion: String?
        let nakshatra: String?
        let nakshatraLord: String?
        let insight: Insight?
        let question: String
        let planetRead: String?
        let houseRead: String?
    }
    struct House: Codable, Equatable, Sendable, Identifiable {
        var id: Int { number }
        let number: Int
        let overview: HouseSummary
        let planets: [String]
        let question: String
        let readable: String?
    }
    struct Angle: Codable, Equatable, Sendable {
        let first: String
        let second: String
        let label: String
        let angle: Int
        let orb: Double
        let orbLabel: String
        let readable: String?
        let lead: String
    }
    struct WheelAspectFact: Codable, Equatable, Sendable {
        let first: String
        let second: String
        let kind: String
        let orb: Double
        let maxOrb: Double
    }
    struct IntroPage: Codable, Equatable, Sendable, Identifiable {
        var id: String { point }
        let point: String
        let meaning: String
        let sign: String
        let line: String
        let body: String
        let moments: [String]
        let readable: String?
    }
    struct Story: Codable, Equatable, Sendable {
        struct Row: Codable, Equatable, Sendable { let label: String; let text: String }
        struct Block: Codable, Equatable, Sendable {
            let type: String
            let text: String?
            let title: String?
            let rows: [Row]
            let items: [String]
            let score: Int?
        }
        struct Chapter: Codable, Equatable, Sendable {
            let title: String
            let blocks: [Block]
            let next: String?
        }
        let name: String?
        let sun: String
        let moon: String?
        let title: String
        let eyebrow: String
        let lead: String
        let minutes: Int
        let chapters: [Chapter]
        let closing: String
    }

    let sun: String
    let moon: String?
    let rising: String?
    let ascendant: Double?
    let timeUnknown: Bool
    let hasHouses: Bool
    let note: String?
    let planets: [Planet]
    let houses: [House]
    let angles: [Angle]
    let introduction: [IntroPage]
    let story: Story?
    let calculation: Calculation?
    var wheelAspects: [WheelAspectFact]? = nil
}
