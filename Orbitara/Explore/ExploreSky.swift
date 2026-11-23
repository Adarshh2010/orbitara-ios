import Foundation
import Observation
import OrbitaraCore

/// One body in the sky right now, in the Western (tropical) zodiac.
struct SkyBody: Identifiable, Equatable {
    let name: String
    let longitude: Double
    let isRetrograde: Bool

    var id: String { name.lowercased() }
    var sign: String { WesternSky.sign(of: longitude) }
    var degree: Int { Int(longitude.truncatingRemainder(dividingBy: 30)) }
    var displayName: String { WesternSky.displayName(name) }
    var symbol: String { WesternSky.symbol(name) }
    var showsRetrograde: Bool { isRetrograde && id != "rahu" && id != "ketu" }
}

/// Explore's names, symbols and plain-English lines (Android: WesternSky in ExploreSections.kt
/// and the helpers in ExploreWestern.kt and ExploreLive.kt), word for word.
enum WesternSky {
    static let signs = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
                        "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]
    static let order = ["sun", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune", "pluto", "rahu", "ketu"]
    /// The bodies you can see with your own eyes.
    static let visible: Set<String> = ["sun", "moon", "mercury", "venus", "mars", "jupiter", "saturn"]

    static func sign(of longitude: Double) -> String {
        signs[min(max(Int(norm(longitude) / 30), 0), 11)]
    }

    nonisolated static func displayName(_ name: String) -> String {
        switch name.lowercased() {
        case "rahu": "North Node"
        case "ketu": "South Node"
        default: name.prefix(1).uppercased() + name.dropFirst()
        }
    }

    /// Text presentation selectors, so these never render as emoji.
    static func symbol(_ name: String) -> String {
        switch name.lowercased() {
        case "sun": "☉"
        case "moon": "☽"
        case "mercury": "☿"
        case "venus": "♀\u{FE0E}"
        case "mars": "♂\u{FE0E}"
        case "jupiter": "♃"
        case "saturn": "♄"
        case "uranus": "♅"
        case "neptune": "♆"
        case "pluto": "♇"
        case "rahu": "☊"
        case "ketu": "☋"
        default: "·"
        }
    }

    static func ordered(_ bodies: [SkyBody]) -> [SkyBody] {
        bodies.filter { order.contains($0.id) }.sorted { (order.firstIndex(of: $0.id) ?? 99) < (order.firstIndex(of: $1.id) ?? 99) }
    }

    private static let means = [
        "sun": "your drive and what you put first",
        "moon": "your mood and what you need to feel safe",
        "mercury": "talking, plans, messages and short trips",
        "venus": "love, friendship, money and what you enjoy",
        "mars": "drive, courage and your temper",
        "jupiter": "growth, luck and big-picture hopes",
        "saturn": "work, limits and the lessons that take time",
        "uranus": "sudden change and the need for freedom",
        "neptune": "dreams, intuition and the things that feel unclear",
        "pluto": "deep change and what you are ready to let go",
        "rahu": "where life is pulling you next",
        "ketu": "old habits you are ready to leave behind",
    ]

    private static let tone = [
        "Aries": "courage and quick starts",
        "Taurus": "patience, comfort and steady effort",
        "Gemini": "curiosity, talk and variety",
        "Cancer": "care, home and feelings",
        "Leo": "confidence, play and being seen",
        "Virgo": "detail, routine and being useful",
        "Libra": "fairness, balance and other people",
        "Scorpio": "depth, focus and honesty about feelings",
        "Sagittarius": "adventure, learning and plain speaking",
        "Capricorn": "discipline, ambition and long-term plans",
        "Aquarius": "independence, friends and new ideas",
        "Pisces": "imagination, kindness and rest",
    ]

    /// One story per body, in plain English, for the planet page.
    static func story(_ body: SkyBody) -> String {
        var text = "\(body.displayName) is associated with \(means[body.id] ?? "one part of your life"). "
        text += "In \(body.sign), it leans toward \(tone[body.sign] ?? "the qualities of that sign")."
        if body.showsRetrograde {
            text += " It is retrograde, which traditionally means a time to review and finish things rather than start new ones."
        }
        return text
    }

    /// One line of astronomy per body (Android: ExplorePlanetSheet).
    static func astronomy(_ id: String) -> String? {
        switch id {
        case "sun": "The centre of the solar system; anchors daylight and seasonal passage."
        case "moon": "Earth's natural satellite; moves about 13° through the sky every 24 hours."
        case "mercury": "Closest planet to the Sun; stays within 28° of it, visible near dawn or dusk."
        case "venus": "The brightest planet; outshines all stars and appears as the morning or evening star."
        case "mars": "The red planet; shines with a distinctive steady ochre glow from iron minerals on its surface."
        case "jupiter": "The solar system's largest planet; outshines the brightest stars and is visible for months."
        case "saturn": "The most distant naked-eye planet; celebrated for its vast ice-and-rock ring system."
        case "uranus": "An ice giant planet; faint enough to require very dark skies or binoculars."
        case "neptune": "The outermost major planet; always requires optical aid to resolve."
        case "rahu", "ketu": "A point where the Moon's orbit crosses the Sun's apparent path. Eclipses happen near it."
        default: nil
        }
    }

    // MARK: For you: whole-sign houses from the reader's Sun sign

    private static let houseMeaning = [
        "you: how you come across and how you start things",
        "money, what you own and what you value",
        "messages, neighbours, siblings and short trips",
        "home, family and rest",
        "love, fun and creativity",
        "work routines, health and daily habits",
        "partners and one-to-one relationships",
        "shared money, intimacy and deep change",
        "travel, study and big ideas",
        "career, reputation and public life",
        "friends, groups and hopes for the future",
        "rest, solitude and what you keep to yourself",
    ]

    static func ordinal(_ n: Int) -> String {
        switch n {
        case 1: "1st"
        case 2: "2nd"
        case 3: "3rd"
        default: "\(n)th"
        }
    }

    /// House number (1–12) a sign falls in, counted from the reader's own sign.
    static func house(from userSign: String, to sign: String) -> Int? {
        guard let u = signs.firstIndex(where: { $0.caseInsensitiveCompare(userSign) == .orderedSame }),
              let s = signs.firstIndex(where: { $0.caseInsensitiveCompare(sign) == .orderedSame })
        else { return nil }
        return (s - u + 12) % 12 + 1
    }

    /// "The Moon is in your 4th house: home, family and rest."
    static func forYouLine(body: String, sign: String, userSign: String?) -> String? {
        guard let userSign, let house = house(from: userSign, to: sign) else { return nil }
        let name = ["sun", "moon"].contains(body.lowercased()) ? "The \(body)" : body
        return "\(name) is in your \(ordinal(house)) house: \(houseMeaning[house - 1])."
    }

    /// Bodies that clear the visibility threshold near the reference city.
    static func upNowLine(_ up: Set<String>) -> String? {
        let names = ["sun", "moon", "mercury", "venus", "mars", "jupiter", "saturn"].filter { up.contains($0) }.map(displayName)
        switch names.count {
        case 0: return nil
        case 1: return "Up now: \(names[0])"
        default: return "Up now: " + names.dropLast().joined(separator: ", ") + " and " + names.last!
        }
    }

    /// "This morning · 9:12 AM", in the reader's own clock format.
    static func momentLabel(_ now: Date) -> String {
        let part = switch Calendar.current.component(.hour, from: now) {
        case 5 ... 11: "This morning"
        case 12 ... 16: "This afternoon"
        case 17 ... 20: "This evening"
        default: "Tonight"
        }
        return part + " · " + now.formatted(date: .omitted, time: .shortened)
    }

    /// "64% lit, waxing · rises 9:41 PM", or whatever is true of the Moon right now.
    static func moonLine(_ m: LocalMoonSky, now: Date, zone: TimeZone) -> String {
        let lit = "\(m.illuminatedPercent)% lit, " + (m.isWaxing ? "waxing" : "waning")
        guard !m.placeLabel.isEmpty else { return lit }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let current = 60 * calendar.component(.hour, from: now) + calendar.component(.minute, from: now)
        func isAhead(_ time: Kotlinx_datetimeLocalTime) -> Bool {
            60 * Int(time.hour) + Int(time.minute) > current
        }
        let when: String
        if m.isUpNow, let set = m.moonset, isAhead(set) {
            when = "sets \(clock(set))"
        } else if m.isUpNow {
            when = "up now"
        } else if let rise = m.moonrise, isAhead(rise) {
            when = "rises \(clock(rise))"
        } else {
            when = "below the horizon"
        }
        return "\(lit) · \(when)"
    }

    static func clock(_ time: Kotlinx_datetimeLocalTime) -> String {
        guard let date = Calendar.current.date(from: DateComponents(hour: Int(time.hour), minute: Int(time.minute))) else { return "" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func norm(_ d: Double) -> Double { (d.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) }
}

/// Explore's dates (Android: shortDate, longDate, eventWhen, liveWhen), in the reader's own order.
enum SkyDates {
    /// A kotlinx-datetime date as a Swift date at local midnight.
    static func date(_ d: Kotlinx_datetimeLocalDate) -> Date {
        let parts = d.description.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? .now
    }

    static func short(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day()) }
    static func long(_ date: Date) -> String { date.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
    static func full(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day().year()) }

    /// "Oct 24, 2026", or "Oct 24 – Nov 13, 2026" for a window.
    static func display(_ e: CosmicEventsRepository.CelestialEvent) -> String {
        let start = date(e.date)
        if let end = e.endDate, end.description != e.date.description {
            let first = e.date.year == end.year ? short(start) : full(start)
            return "\(first) – \(full(date(end)))"
        }
        return full(start)
    }

    static func when(_ e: CosmicEventsRepository.CelestialEvent) -> String {
        if e.isActive { return e.type == .retrograde ? "In progress" : "Today" }
        let days = e.daysUntil
        if days == 1 { return "Tomorrow" }
        if (2 ... 13).contains(days) { return "In \(days) days" }
        if (14 ... 60).contains(days) { return "In \(days / 7) weeks" }
        return display(e)
    }

    /// The catalog also stores coarse search samples for stations and planet meetings.
    static func preciseEventTime(_ e: CosmicEventsRepository.CelestialEvent) -> Date? {
        guard let ms = e.startEpochMs?.int64Value else { return nil }
        switch e.type {
        case .fullMoon, .supermoon, .lunarEclipse, .solarEclipse, .equinox:
            return Date(timeIntervalSince1970: Double(ms) / 1000)
        default:
            return nil
        }
    }

    static func live(_ e: CosmicEventsRepository.CelestialEvent, now: Date) -> String {
        if let peak = preciseEventTime(e) {
            let seconds = peak.timeIntervalSince(now)
            if seconds == 0 { return "now" }
            if (0 ..< 48 * 3600).contains(seconds) {
                let minutes = Int(seconds / 60)
                if minutes == 0 { return "in less than a minute" }
                let h = minutes / 60, m = minutes % 60
                return h > 0 ? "in \(h) h \(m) min" : "in \(m) min"
            }
            if Calendar.current.isDate(peak, inSameDayAs: now) { return "earlier today" }
        }
        let phrase = when(e)
        return phrase.prefix(1).lowercased() + phrase.dropFirst()
    }
}

/// The current sky with horizon estimates for the phone's geographic time zone.
@Observable
final class LiveSkyModel {
    private(set) var bodies: [SkyBody]?
    private(set) var ascendant: Double?
    private(set) var horizonLabel: String?
    private(set) var upNow: Set<String> = []
    private(set) var moon: LocalMoonSky?
    private(set) var now = Date()
    private(set) var zone = TimeZone.current
    private(set) var mercuryRetrograde = false
    private(set) var mercuryChangesOn: Date?
    private var mercuryDay: Date?
    private var mercuryZone: TimeZone?

    func refresh(clock: Date = .now, zone: TimeZone = .current) {
        now = Date(timeIntervalSince1970: floor(clock.timeIntervalSince1970 / 60) * 60)
        self.zone = zone
        let horizon = SkyHorizon.reference(for: zone)
        horizonLabel = horizon?.label
        let lat = horizon?.latitude ?? 0, lon = horizon?.longitude ?? 0
        // A UTC cast picks the same instant in both occurrences of a repeated local hour.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        let time = String(format: "%02d:%02d", parts.hour ?? 12, parts.minute ?? 0)
        let epochMs = Int64(now.timeIntervalSince1970 * 1000)
        let engine = PlanetaryTransitEngine.shared
        let jd = engine.julianDay(epochMs: epochMs)
        let ayanamsa = engine.ayanamsaAt(jd: jd)

        if let year = parts.year, let month = parts.month, let day = parts.day,
           let chart = Sky.shared.castNatal(year: Int32(year), month: Int32(month), day: Int32(day), time24: time, zoneId: "UTC", latitude: lat, longitude: lon) {
            let planets = chart.planets.filter { $0.name != "Ascendant" }
            bodies = planets.map {
                SkyBody(name: $0.name, longitude: WesternSky.norm($0.longitude + ayanamsa), isRetrograde: $0.isRetrograde)
            }
            ascendant = horizon == nil ? nil : chart.planets.first { $0.name == "Ascendant" }
                .map { WesternSky.norm($0.longitude + ayanamsa) }
        } else {
            bodies = []
            ascendant = nil
        }

        moon = Sky.shared.moon(latitude: lat, longitude: lon, zoneId: zone.identifier,
            epochMs: epochMs, placeLabel: horizon?.label ?? "")
        upNow = horizon == nil ? [] : visibleNow(lat: lat, lon: lon, jd: jd)
        findMercury()
    }

    /// The Moon uses its true altitude. Other bodies use the ecliptic with a visibility margin.
    private func visibleNow(lat: Double, lon: Double, jd: Double) -> Set<String> {
        var up = Set<String>()
        for body in bodies ?? [] where WesternSky.visible.contains(body.id) && body.id != "moon" {
            let altitude = Self.altitude(longitude: body.longitude, jd: jd, lat: lat, lon: lon)
            if altitude > (body.id == "sun" ? 0 : 8) { up.insert(body.id) }
        }
        if moon?.isUpNow == true { up.insert("moon") }
        return up
    }

    private static func altitude(longitude: Double, jd: Double, lat: Double, lon: Double) -> Double {
        let engine = PlanetaryTransitEngine.shared
        let rad = Double.pi / 180
        let eps = engine.meanObliquityDeg(jd: jd) * rad
        let lam = longitude * rad
        let ra = atan2(sin(lam) * cos(eps), cos(lam))
        let dec = asin(sin(eps) * sin(lam))
        let lst = WesternSky.norm(engine.gmstDeg(jd: jd) + lon) * rad
        let h = lst - ra
        let phi = lat * rad
        return asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h)) / rad
    }

    /// Mercury's direction now and the next station, a day at a time up to 150 days (Android:
    /// mercuryStatus).
    private func findMercury() {
        func retrograde(at date: Date) -> Bool {
            Sky.shared.positions(epochMs: Int64(date.timeIntervalSince1970 * 1000)).first { $0.name == "Mercury" }?.isRetrograde ?? false
        }
        let current = bodies?.first { $0.id == "mercury" }?.isRetrograde ?? retrograde(at: now)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let day = calendar.startOfDay(for: now)
        guard mercuryDay != day || mercuryZone != zone || mercuryRetrograde != current else { return }
        mercuryDay = day
        mercuryZone = zone
        mercuryRetrograde = current
        mercuryChangesOn = nil
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        for d in 1 ... 150 {
            guard let day = calendar.date(byAdding: .day, value: d, to: noon) else { break }
            if retrograde(at: day) != current {
                mercuryChangesOn = calendar.startOfDay(for: day)
                break
            }
        }
    }

    /// The sentence people actually search for.
    var mercuryLine: String {
        if mercuryRetrograde, let date = mercuryChangesOn { return "Mercury is retrograde until \(SkyDates.short(date))" }
        if mercuryRetrograde { return "Mercury is retrograde" }
        if let date = mercuryChangesOn, date < Calendar.current.date(byAdding: .day, value: 45, to: .now) ?? .now {
            return "Mercury is direct. Next retrograde starts \(SkyDates.short(date))"
        }
        return "Mercury is direct"
    }
}
