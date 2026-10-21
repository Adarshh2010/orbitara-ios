import Foundation
import OrbitaraCore

/// Supplies facts from the shared engine. Missing birth details never become invented placements.
enum AskContext {
    static func build(_ profile: UserProfile) -> String {
        var lines = [
            "Verified User Profile:",
            "Name: \(profile.name)",
            "Birth date: \(profile.birthYear)-\(profile.birthMonth)-\(profile.birthDay)",
            "Birth time: \(profile.birthTime.isEmpty ? "Not specified" : profile.birthTime)",
            "Birth place: \(profile.birthPlace)",
            "Gender: \(profile.gender)",
            "Core focus: \(profile.coreFocus)",
            "Profession: \(profile.professionalStatus)",
            "Today: \(ISO8601DateFormatter().string(from: .now))",
        ]
        if (0 ... 10).contains(profile.lifeScore) { lines.append("Self-rated life score: \(profile.lifeScore)/10") }
        let time = profile.birthTime.split(separator: ":")
        if let year = Int32(profile.birthYear),
           time.count == 2, let hour = Int(time[0]), let minute = Int(time[1]),
           (0 ... 23).contains(hour), (0 ... 59).contains(minute),
           let zone = profile.timeZoneId, TimeZone(identifier: zone) != nil,
           let lat = profile.latitude, let lon = profile.longitude,
           let chart = Sky.shared.castNatal(year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay),
                                            time24: profile.birthTime, zoneId: zone, latitude: lat, longitude: lon) {
            let western = Sky.shared.westernView(chart: chart, year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay))
            lines.append("Verified Natal Chart (Western tropical zodiac):")
            for planet in western.planets {
                lines.append("\(planet.name): \(planet.rasiName), longitude \(planet.longitude), house \(planet.house), retrograde \(planet.isRetrograde)")
            }
        } else {
            lines.append("A verified natal chart is unavailable because exact birth time, coordinates or time zone are missing. Do not invent houses, rising sign, Moon placement or dasha periods.")
        }
        let engine = PlanetaryTransitEngine.shared
        let jd = engine.julianDay(epochMs: Int64(Date().timeIntervalSince1970 * 1000))
        let positions = engine.tropicalLongitudes(jd: jd)
        lines.append("Sky now (tropical longitudes, degrees):")
        for name in engine.WESTERN_BODIES {
            if let value = positions[name] { lines.append("\(name): \(value.doubleValue)") }
        }
        return String(lines.joined(separator: "\n").prefix(12_000))
    }
}
