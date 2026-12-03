import Foundation
import OrbitaraCore

/// Immutable values cross to the calculation worker; no UI or account state is read there.
nonisolated private struct ReportBirthInput: Sendable {
    let name: String
    let date: String
    let time: String
    let zone: String?
    let latitude: Double?
    let longitude: Double?
    let locale: String
}

// Kotlin report facts expose immutable properties. They are created on one worker, then
// handed to the main actor and only read while building text, never mutated or shared again.
nonisolated private enum PersonalFacts: @unchecked Sendable {
    case natal(NatalFacts)
    case year(YearFacts)

    static func calculate(_ input: ReportBirthInput, year: Bool) -> PersonalFacts? {
        let lat = input.latitude.map { KotlinDouble(double: $0) }
        let lon = input.longitude.map { KotlinDouble(double: $0) }
        if year {
            guard let chart = ReportFacts.shared.chart(name: input.name, birthDate: input.date, time24: input.time,
                zoneId: input.zone, latitude: lat, longitude: lon) else { return nil }
            return .year(ReportFacts.shared.year(chart: chart, locale: input.locale))
        }
        guard let facts = ReportFacts.shared.natal(name: input.name, birthDate: input.date, time24: input.time,
            zoneId: input.zone, latitude: lat, longitude: lon) else { return nil }
        return .natal(facts)
    }
}

struct PreparedPersonalReport: PreparedReport {
    let kind: ReportKind
    let payload: [String: Any]
    let key: String
    let preview: ReportDocument
    private let facts: PersonalFacts
    private let birthLabel: String

    static func prepare(profile: UserProfile, kind: ReportKind) async -> PreparedPersonalReport? {
        guard kind != .compatibility, let year = Int(profile.birthYear) else { return nil }
        let input = ReportBirthInput(name: profile.name, date: String(format: "%04d-%02d-%02d", year, profile.birthMonth, profile.birthDay),
            time: profile.birthTime, zone: profile.timeZoneId, latitude: profile.latitude, longitude: profile.longitude,
            locale: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"))
        let isYear = kind == .year2027
        guard let facts = await Task.detached(priority: .userInitiated, operation: { PersonalFacts.calculate(input, year: isYear) }).value,
              !Task.isCancelled else { return nil }
        let json: String
        switch facts {
        case .natal(let f): json = ReportFacts.shared.natalJson(f: f, locale: input.locale)
        case .year(let f): json = ReportFacts.shared.yearJson(f: f)
        }
        guard let payload = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let key = ReportArchive.key(facts: payload, kind: kind) else { return nil }
        let label = input.date + (profile.birthPlace.isEmpty ? "" : " · " + profile.birthPlace)
        let fullJSON: String
        switch facts {
        case .natal(let f): fullJSON = ReportContent.shared.natalDocument(facts: f, proseJson: nil, birthLabel: label)
        case .year(let f): fullJSON = ReportContent.shared.yearDocument(facts: f, proseJson: nil, birthLabel: label)
        }
        guard let document = try? JSONDecoder().decode(ReportDocument.self, from: Data(fullJSON.utf8)), document.isComplete else { return nil }
        return PreparedPersonalReport(kind: kind, payload: payload, key: key, preview: document.preview, facts: facts, birthLabel: label)
    }

    /// What a reader of the year report is buying, counted from their own year (Android: yearInside).
    var yearInside: [(title: String, body: String)] {
        guard case .year(let f) = facts else { return [] }
        let dates = f.months.reduce(0) { $0 + $1.bestDays.count }
        let care = f.months.reduce(0) { $0 + $1.careDays.count }
        return [
            ("All 12 months", "What each month asks of you, and one thing to do in it."),
            (dates > 0 ? "\(dates) good dates" : "Your good dates",
             care > 0 ? "Plus \(care) days to take gently, so you can plan around them." : "Days to plan the things that matter."),
            ("Love, work and money", "Each read on its own, with clear moves to make."),
            ("A letter for your year", "Three priorities in order, and a letter written to you."),
        ]
    }

    func document(prose: [String: Any]?) -> ReportDocument? {
        let json = prose.flatMap { try? JSONSerialization.data(withJSONObject: $0) }.flatMap { String(data: $0, encoding: .utf8) }
        let result: String
        switch facts {
        case .natal(let f): result = ReportContent.shared.natalDocument(facts: f, proseJson: json, birthLabel: birthLabel)
        case .year(let f): result = ReportContent.shared.yearDocument(facts: f, proseJson: json, birthLabel: birthLabel)
        }
        return try? JSONDecoder().decode(ReportDocument.self, from: Data(result.utf8))
    }
}
