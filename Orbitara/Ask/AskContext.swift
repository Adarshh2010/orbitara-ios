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
        let normalizedTime = BirthClock.shared.normalize(raw: profile.birthTime)
        let time = normalizedTime?.split(separator: ":") ?? []
        if let year = Int32(profile.birthYear),
           time.count == 2, let hour = Int(time[0]), let minute = Int(time[1]),
           (0 ... 23).contains(hour), (0 ... 59).contains(minute),
           let zone = profile.timeZoneId, TimeZone(identifier: zone) != nil,
           let lat = profile.latitude, let lon = profile.longitude,
           let chart = Sky.shared.castNatal(year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay),
                                            time24: normalizedTime!, zoneId: zone, latitude: lat, longitude: lon) {
            let western = Sky.shared.westernView(chart: chart, year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay))
            lines.append("Verified Natal Chart (Western tropical zodiac):")
            for planet in western.planets {
                lines.append("\(planet.name): \(planet.rasiName), longitude \(planet.longitude), house \(planet.house), retrograde \(planet.isRetrograde)")
            }
        } else {
            lines.append("A verified natal chart is unavailable because exact birth time, coordinates or time zone are missing. Do not invent houses, rising sign, Moon placement or dasha periods.")
        }
        if let person = YourPersonStore.shared.current {
            // With their birth time and place, their chart is cast for that minute: a rising sign
            // and an exact Moon (as on Android). Their houses are never listed.
            if let moment = person.moment, let chart = moment.chart(name: person.name, day: person.day, month: person.month, year: person.year) {
                let sign = { (name: String) in chart.planets.first { $0.name == name }?.sign ?? "unknown" }
                lines.append("Your person (cast for the minute and place they were born): \(person.name), born \(person.year)-\(person.month)-\(person.day) at \(moment.time) in \(moment.place).")
                lines.append("Their Western (tropical) placements: Sun \(chart.sun), Moon \(chart.moon ?? "unknown"), Venus \(sign("Venus")), Mars \(sign("Mars")), Rising \(chart.rising ?? "unknown").")
                lines.append("Their birth time and place are known: you may use their rising sign and exact Moon. Their houses are not listed, so never name a house overlay.")
            } else {
                lines.append("Your person: \(person.name), born \(person.year)-\(person.month)-\(person.day). Sun sign: \(person.sign). Their birth time and place are unknown; do not invent their Moon, rising sign or houses.")
            }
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
