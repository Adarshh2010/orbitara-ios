import Foundation

/// The ActivityKit payload contains public sky facts, never profile fields or private writing.
nonisolated struct SkyLiveSnapshot: Codable, Hashable, Sendable {
    let version: Int
    let target: String
    let kind: String
    let title: String
    let detail: String
    let status: String
    let symbol: String
    let capturedAt: Int64
    let validUntil: Int64
    let endsAt: Int64
    let zoneId: String
    let percent: Int?
    let waxing: Bool?
    let momentAt: Int64?
    let momentLabel: String?
    let secondaryAt: Int64?
    let secondaryLabel: String?
    let dateOnly: Bool

    var capturedDate: Date { Self.date(capturedAt) }
    var staleDate: Date { Self.date(validUntil) }
    var endDate: Date { Self.date(endsAt) }
    var momentDate: Date? { momentAt.map(Self.date) }
    var secondaryDate: Date? { secondaryAt.map(Self.date) }
    var timeZone: TimeZone { TimeZone(identifier: zoneId) ?? .gmt }
    static func date(_ milliseconds: Int64) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }
    static func milliseconds(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }
    static func validTarget(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 80 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_-".contains($0)) }
    }
    var url: URL {
        if target == "moon" { return URL(string: "orbitara://moon")! }
        var parts = URLComponents(); parts.scheme = "orbitara"; parts.host = "sky-event"
        parts.queryItems = [URLQueryItem(name: "id", value: target)]
        return parts.url ?? URL(string: "orbitara://explore")!
    }
    func reusable(target: String, now: Date, limit: Date) -> Bool {
        let current = Self.milliseconds(now), ceiling = Self.milliseconds(limit)
        guard version == 1, self.target == target, Self.validTarget(target), kind == (target == "moon" ? "moon" : "event"),
              !title.isEmpty, title.count <= 100, detail.count <= 200, status.count <= 100,
              TimeZone(identifier: zoneId) != nil, capturedAt <= current + 5000, current - capturedAt <= 120000,
              validUntil > current, validUntil <= endsAt, endsAt <= ceiling + 1, endsAt > current,
              endsAt - capturedAt <= 8 * 3600000 else { return false }
        if let percent, !(0...100).contains(percent) { return false }
        if let momentAt, momentAt <= current || momentAt > endsAt || momentLabel?.isEmpty != false { return false }
        return (try? JSONEncoder().encode(self).count).map { $0 < 3000 } ?? false
    }
}

nonisolated struct SkyLiveInput: Equatable, Sendable {
    let latitude: Double?
    let longitude: Double?
    let zoneId: String
}
