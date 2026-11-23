import Foundation

nonisolated struct KeptReading: Codable, Equatable, Sendable {
    let dateKey: String
    let headline: String
    let text: String
    var hasUsableText: Bool { ReadingText.isUsable(text) }
}

nonisolated struct PublishedReading: Codable, Equatable, Sendable {
    let headline: String
    let text: String
    var isGeneralGuidance: Bool? = nil
    var isPublished: Bool { isGeneralGuidance != true && ReadingText.isUsable(text) }
}

nonisolated struct TimelineReading: Equatable, Identifiable, Sendable {
    let dateKey: String
    let headline: String
    let text: String
    let seenHere: Bool
    var id: String { dateKey }

    init(dateKey: String, headline: String, text: String, seenHere: Bool) {
        self.dateKey = dateKey
        self.headline = ReadingText.optional(headline)
        self.text = text
        self.seenHere = seenHere
    }
}

/// Local display dates always use the backend's Gregorian key, independent of phone calendar.
enum ReadingDates {
    static func date(_ key: String, zone: TimeZone = .current) -> Date? {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return date
    }

    static func long(_ key: String) -> String {
        date(key)?.formatted(.dateTime.weekday(.wide).day().month(.wide).year()) ?? key
    }
}
