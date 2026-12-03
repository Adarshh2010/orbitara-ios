import Foundation
import OrbitaraCore

/// Supplies facts from the shared engine. Missing birth details never become invented placements.
enum AskContext {
    struct Prepared {
        let text: String
        let hasNatalChart: Bool
        let epochMs: Int64
        let siderealAscendant: Double?
        /// Traditional meanings of their own placements; last, so a long context drops these first.
        var meanings = ""

        func includingTransits() async -> String {
            let transits = await AskTransitContext.shared.lines(epochMs: epochMs, ascendant: siderealAscendant)
            return String((text + "\n\n" + transits + (meanings.isEmpty ? "" : "\n\n" + meanings)).prefix(12_000))
        }
    }

    static func build(_ profile: UserProfile) -> Prepared {
        let now = Date.now
        var lines = [
            "Verified User Profile:",
            "Name: \(profile.name)",
            "Birth date: \(profile.birthYear)-\(profile.birthMonth)-\(profile.birthDay)",
            "Birth time: \(profile.birthTime.isEmpty ? "Not specified" : profile.birthTime)",
            "Birth place: \(profile.birthPlace)",
            "Gender: \(profile.gender)",
            "Core focus: \(profile.coreFocus)",
            "Profession: \(profile.professionalStatus)",
            "Today: \(ISO8601DateFormatter().string(from: now))",
        ]
        if (0 ... 10).contains(profile.lifeScore) { lines.append("Self-rated life score: \(profile.lifeScore)/10") }
        let normalizedTime = BirthClock.shared.normalize(raw: profile.birthTime)
        let time = normalizedTime?.split(separator: ":") ?? []
        var hasNatalChart = false
        var siderealAscendant: Double?
        var natal: NatalChartData?
        if let year = Int32(profile.birthYear),
           let month = Int32(exactly: profile.birthMonth), let day = Int32(exactly: profile.birthDay),
           time.count == 2, let hour = Int(time[0]), let minute = Int(time[1]),
           (0 ... 23).contains(hour), (0 ... 59).contains(minute),
           let zone = profile.timeZoneId, TimeZone(identifier: zone) != nil,
           let lat = profile.latitude, let lon = profile.longitude,
           (-90 ... 90).contains(lat), (-180 ... 180).contains(lon),
           let normalizedTime,
           let chart = Sky.shared.castNatal(year: year, month: month, day: day,
                                            time24: normalizedTime, zoneId: zone, latitude: lat, longitude: lon) {
            let western = Sky.shared.westernView(chart: chart, year: year, month: month, day: day)
            natal = chart
            hasNatalChart = !western.planets.isEmpty
            siderealAscendant = chart.getPlanet(name: "Ascendant")?.longitude
            // Same facts as Android: Vedic degrees, nakshatras and lords, all 12 house signs and rulers,
            // Western placements and houses, and the five calculated aspects with their orbs.
            lines.append(AskChartFacts.shared.facts(chart: chart, year: year, month: month, day: day))
            let dasha = VimshottariDasha.shared.askContext(chart: chart, year: year, month: month, day: day,
                todayKey: DailyHoroscopeService.dateKey(now))
            if dasha.isEmpty {
                lines.append("Verified Vimshottari dasha periods are unavailable. Do not infer them.")
            } else {
                lines.append(dasha)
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
        let epochMs = Int64(now.timeIntervalSince1970 * 1000)
        let jd = engine.julianDay(epochMs: epochMs)
        let positions = engine.tropicalLongitudes(jd: jd)
        lines.append("Sky now (tropical longitudes, degrees):")
        for name in engine.WESTERN_BODIES {
            if let value = positions[name] { lines.append("\(name): \(value.doubleValue)") }
        }
        return Prepared(text: lines.joined(separator: "\n"), hasNatalChart: hasNatalChart, epochMs: epochMs,
                        siderealAscendant: siderealAscendant,
                        meanings: YourSkyBridge.shared.askFacts(birthDay: Int32(clamping: profile.birthDay), chart: natal,
                            risingSign: siderealAscendant.map { SkyAheadBridge.shared.signOf(siderealLongitude: $0) } ?? -1,
                            isoDate: DailyHoroscopeService.dateKey(now), zoneId: TimeZone.current.identifier))
    }
}

/// Keeps the shared ephemeris scans off the main actor and serializes access to its transit caches.
private actor AskTransitContext {
    static let shared = AskTransitContext()

    func lines(epochMs: Int64, ascendant: Double?) -> String {
        guard !Task.isCancelled else { return "" }
        let engine = PlanetaryTransitEngine.shared
        let ascendantSign = ascendant.flatMap { longitude in
            longitude.isFinite && longitude != 0 ? Int(norm360(longitude) / 30) : nil
        }
        let ordinals = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th", "11th", "12th"]
        func house(_ sign: Int32) -> String {
            guard let ascendantSign, (0..<12).contains(sign) else { return "" }
            return ", your \(ordinals[(Int(sign) - ascendantSign + 12) % 12]) house"
        }

        let stays = engine.signStays(names: ["Jupiter", "Saturn"], atMs: epochMs, horizonDays: 1100,
                                    lookbackDays: 1100, stepDays: 4)
        let current = stays.map { stay in
            var line = "\(stay.planet) in \(stay.rashiName)" + house(stay.rashiIndex)
            if stay.isRetrograde { line += ", currently retrograde" }
            if let entered = stay.enteredOn { line += ", since \(entered)" }
            if let exit = stay.leavesOn {
                line += stay.leavesWhileRetrograde ? ", briefly dips back out around \(exit) then returns" : ", leaves around \(exit)"
            }
            return line + "."
        }
        guard !Task.isCancelled else { return "" }
        let ahead = engine.ingressesAhead(years: 10, atMs: epochMs, stepDays: 5).map { ingress in
            let month = ingress.on.description().prefix(7)
            let direction = ingress.retrograde ? " (moving backwards, a short return)" : ""
            return "\(month): \(ingress.planet) enters \(ingress.rashiName)" + house(ingress.rashiIndex) + direction
        }
        let basis = ascendantSign == nil ? "Personal transit houses are unavailable." : "Houses are whole-sign from the sidereal birth ascendant."
        return (["Transit windows (computed, sidereal Lahiri). \(basis)"] + current
                + ["", "Jupiter and Saturn ahead (computed sidereal sign changes, next 10 years):"] + ahead)
            .joined(separator: "\n")
    }
}
