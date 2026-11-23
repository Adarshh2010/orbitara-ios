import Foundation
import OrbitaraCore

extension LibraryProgressStore {
    static let shared = LibraryProgressStore(storage: LibraryProgressStorage(directory:
        URL.applicationSupportDirectory.appendingPathComponent("OrbitaraLibrary", isDirectory: true)),
        account: { AuthService.shared.accountKey }, known: { Readables.shared.get(id: $0) != nil })
}

enum LibraryReadingBridge {
    static var day: Int64? {
        LibraryReadingPolicy.shared.dayNumber(date: DailyHoroscopeService.dateKey())?.int64Value
    }
    static func recent(_ value: LibraryProgressSnapshot, day: Int64) -> Set<String> {
        guard let data = try? JSONEncoder().encode(value.opened) else { return [] }
        let raw = LibraryReadingPolicy.shared.recentJson(opened: String(decoding: data, as: UTF8.self), day: day)
        return (try? JSONDecoder().decode(Set<String>.self, from: Data(raw.utf8))) ?? []
    }
    static func placements(profile: UserProfile?, chart: ChartSnapshot?) -> [String: String] {
        guard let profile, let year = Int(profile.birthYear),
              LibraryReadingPolicy.shared.dayNumber(date: String(format: "%04d-%02d-%02d",
                  year, profile.birthMonth, profile.birthDay)) != nil else { return [:] }
        var result = ["Sun": chart?.sun ?? SunSign.name(profile: profile)]
        guard let chart, !chart.timeUnknown,
              profile.timeZoneId.flatMap(TimeZone.init(identifier:)) != nil else { return result }
        for planet in chart.planets where planet.longitude.isFinite {
            if LibraryCatalog.shared.placementId(planet: planet.name, sign: planet.sign) != nil { result[planet.name] = planet.sign }
        }
        if let rising = chart.rising { result["Rising"] = rising }
        return result
    }
}
