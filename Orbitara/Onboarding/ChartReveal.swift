import Foundation
import OrbitaraCore

/// The arithmetic the chart reveal shows on screen (Android: data/ChartMath.kt), as plain
/// functions of real inputs. Each is the textbook form a reader can check by hand:
///
///  - Julian Day: Meeus, *Astronomical Algorithms* (2nd ed.), eq. 7.1, Gregorian calendar.
///  - Greenwich mean sidereal time: Meeus eq. 12.4.
///  - Mean obliquity: the linear term of Meeus 22.2, `23.4393° − 0.0000004°·D`.
///  - Ascendant: `atan2(cos θ, −(sin θ·cos ε + tan φ·sin ε))`, θ = local sidereal time.
///  - Lahiri ayanamsa: the same linear model the engine uses.
///
/// The cast chart stays the source of truth for displayed positions; these values drive the film
/// and are checked against the chart before any of them is shown as a result.
enum ChartMath {
    static let j2000 = 2_451_545.0
    static let signs = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
                        "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]

    /// Every intermediate of Meeus 7.1, so the screen can print the working, not just the answer.
    struct JulianDayWorking {
        let year: Int
        let month: Int
        let day: Double
        let a: Int
        let b: Int
        let yearTerm: Int
        let monthTerm: Int
        let jd: Double
        /// January or February counted as month 13 or 14 of the previous year.
        let shifted: Bool
    }

    static func julianDayWorking(year: Int, month: Int, dayWithFraction: Double) -> JulianDayWorking {
        var y = year, m = month
        let shifted = m <= 2
        if shifted { y -= 1; m += 12 }
        let a = Int(floor(Double(y) / 100))
        let b = 2 - a + Int(floor(Double(a) / 4))
        let yearTerm = Int(floor(365.25 * Double(y + 4716)))
        let monthTerm = Int(floor(30.6001 * Double(m + 1)))
        let jd = Double(yearTerm + monthTerm) + dayWithFraction + Double(b) - 1524.5
        return JulianDayWorking(year: y, month: m, day: dayWithFraction, a: a, b: b, yearTerm: yearTerm, monthTerm: monthTerm, jd: jd, shifted: shifted)
    }

    static func gmstDeg(_ jd: Double) -> Double {
        let d = jd - j2000, t = d / 36_525
        return norm360(280.46061837 + 360.98564736629 * d + 0.000387933 * t * t - t * t * t / 38_710_000)
    }

    static func lstDeg(_ gmst: Double, east longitude: Double) -> Double { norm360(gmst + longitude) }
    static func obliquityDeg(_ jd: Double) -> Double { 23.4393 - 0.0000004 * (jd - j2000) }

    /// Latitude is held inside the polar circles, as the engine does.
    static func ascendantDeg(lst: Double, latitude: Double, obliquity: Double) -> Double {
        let theta = lst * .pi / 180
        let phi = min(max(latitude, -66), 66) * .pi / 180
        let eps = obliquity * .pi / 180
        return norm360(atan2(cos(theta), -(sin(theta) * cos(eps) + tan(phi) * sin(eps))) * 180 / .pi)
    }

    static func lahiriAyanamsaDeg(_ jd: Double) -> Double { 23.85306 + 0.0139552 * (jd - j2000) / 365.25 }
    static func norm360(_ deg: Double) -> Double { (deg.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) }
    static func signIndex(_ longitude: Double) -> Int { min(max(Int(floor(norm360(longitude) / 30)), 0), 11) }
    static func signOf(_ longitude: Double) -> String { signs[signIndex(longitude)] }
    static func degreeInSign(_ longitude: Double) -> Double { norm360(longitude) - Double(signIndex(longitude)) * 30 }
    static func distanceToSignEdge(_ longitude: Double) -> Double { let d = degreeInSign(longitude); return min(d, 30 - d) }
    static func separation(_ a: Double, _ b: Double) -> Double { abs(norm360(a - b + 180) - 180) }

    /// "25° 56′", degrees and arc-minutes within the sign.
    static func degreeMinutes(_ longitude: Double) -> String {
        let within = degreeInSign(longitude)
        var d = Int(floor(within))
        var m = Int(floor((within - Double(d)) * 60 + 1e-9))
        if m >= 60 { d += 1; m -= 60 }
        return "\(d)° \(String(format: "%02d", m))′"
    }

    /// Fixed decimals with a true minus sign.
    static func fixed(_ value: Double, _ places: Int) -> String {
        String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), value).replacingOccurrences(of: "-", with: "−")
    }

    /// "28.61°N 77.21°E"
    static func coordinates(_ latitude: Double, _ longitude: Double) -> String {
        "\(fixed(abs(latitude), 2))°\(latitude < 0 ? "S" : "N") \(fixed(abs(longitude), 2))°\(longitude < 0 ? "W" : "E")"
    }
}

/// The three placements the reveal resolves, in the order they are read.
enum RevealPoint: Int, CaseIterable {
    case rising, moon, sun

    var label: String {
        switch self {
        case .rising: "Rising"
        case .moon: "Moon"
        case .sun: "Sun"
        }
    }
}

/// One resolved placement, in the tropical zodiac the reveal speaks; the sidereal sign is kept so
/// the screen can say so honestly when the two zodiacs disagree.
struct RevealPlacement {
    let point: RevealPoint
    let longitude: Double
    let westernSign: String?
    let vedicSign: String?

    var sign: String { ChartMath.signOf(longitude) }
    var signIndex: Int { ChartMath.signIndex(longitude) }
    var degreeLabel: String { ChartMath.degreeMinutes(longitude) }
}

/// Everything the reveal prints (Android: data/ChartReveal.kt, ChartRevealFacts), derived from the
/// real birth inputs and the cast chart. A value is nil until it genuinely exists; the film says
/// less when one is missing and never fills a gap.
struct ChartRevealFacts {
    struct UTC { let year, month, day, hour, minute: Int }

    var knownTime = false
    var exactMoment = false
    var birthDay: (year: Int, month: Int, day: Int)?
    var dateLabel = ""
    var timeLabel: String?
    var placeLabel = ""
    var placeShort = ""
    var latitude: Double?
    var longitude: Double?
    var utcOffset: String?
    var utc: UTC?
    var julian: ChartMath.JulianDayWorking?
    var gmst: Double?
    var lst: Double?
    var obliquity: Double?
    var ascendantComputed: Double?
    var ascendantTropical: Double?
    var ascendantFormulaAgrees = true
    var ayanamsa: Double?
    var rising: RevealPlacement?
    var moon: RevealPlacement?
    var sun: RevealPlacement?

    var hasCoordinates: Bool { latitude != nil && longitude != nil && utcOffset != nil }
    var hasPositions: Bool { sun != nil || moon != nil }
    var jd: Double? { julian?.jd }
    var daysFromJ2000: Double? { julian.map { $0.jd - ChartMath.j2000 } }
    var coordinatesLabel: String? {
        guard let latitude, let longitude else { return nil }
        return ChartMath.coordinates(latitude, longitude)
    }
    /// The longitude the ring is turned by, so the ascendant sits on the eastern horizon.
    var ringRotation: Double { rising?.longitude ?? 0 }

    func placement(_ point: RevealPoint) -> RevealPlacement? {
        switch point {
        case .rising: rising
        case .moon: moon
        case .sun: sun
        }
    }

    /// Builds the facts from the profile and, once it exists, the cast (sidereal) chart.
    static func make(profile: UserProfile, chart: NatalChartData?) -> ChartRevealFacts {
        var f = ChartRevealFacts()
        let parts = BirthClock.shared.normalize(raw: profile.birthTime)?.split(separator: ":").compactMap { Int($0) } ?? []
        let hasTime = parts.count == 2 && (0 ... 23).contains(parts[0]) && (0 ... 59).contains(parts[1])
        f.knownTime = hasTime
        let hour = hasTime ? parts[0] : 12
        let minute = hasTime ? parts[1] : 0
        let year = Int(profile.birthYear) ?? 0
        let zone = profile.timeZoneId.flatMap(TimeZone.init(identifier:))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone ?? .gmt
        f.placeLabel = profile.birthPlace.trimmingCharacters(in: .whitespaces)
        f.placeShort = profile.birthPlace.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        f.latitude = profile.latitude.flatMap { (-90...90).contains($0) ? $0 : nil }
        f.longitude = profile.longitude.flatMap { (-180...180).contains($0) ? $0 : nil }

        guard profile.hasValidBirthDate,
              let local = calendar.date(from: DateComponents(year: year, month: profile.birthMonth, day: profile.birthDay, hour: hour, minute: minute))
        else { return f }
        f.birthDay = (year, profile.birthMonth, profile.birthDay)
        let labels = DateFormatter()
        labels.timeZone = zone
        labels.dateStyle = .medium
        labels.timeStyle = .none
        f.dateLabel = labels.string(from: local)
        if hasTime {
            labels.dateStyle = .none
            labels.timeStyle = .short
            f.timeLabel = labels.string(from: local)
        }

        if let zone, f.latitude != nil, f.longitude != nil {
            f.exactMoment = hasTime
            let seconds = zone.secondsFromGMT(for: local)
            f.utcOffset = String(format: "%@%02d:%02d", seconds < 0 ? "-" : "+", abs(seconds) / 3600, abs(seconds) % 3600 / 60)
            var utcCalendar = Calendar(identifier: .gregorian)
            utcCalendar.timeZone = TimeZone(identifier: "UTC")!
            let c = utcCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: local)
            let utc = UTC(year: c.year ?? year, month: c.month ?? 1, day: c.day ?? 1, hour: c.hour ?? 0, minute: c.minute ?? 0)
            f.utc = utc
            let julian = ChartMath.julianDayWorking(year: utc.year, month: utc.month,
                                                    dayWithFraction: Double(utc.day) + (Double(utc.hour) + Double(utc.minute) / 60) / 24)
            f.julian = julian
            let gmst = ChartMath.gmstDeg(julian.jd)
            f.gmst = gmst
            if let lon = f.longitude { f.lst = ChartMath.lstDeg(gmst, east: lon) }
            f.obliquity = ChartMath.obliquityDeg(julian.jd)
            if hasTime, let lst = f.lst, let lat = f.latitude, let eps = f.obliquity {
                f.ascendantComputed = ChartMath.ascendantDeg(lst: lst, latitude: lat, obliquity: eps)
            }
        }

        guard let chart, !chart.planets.isEmpty else { return f }
        let western = Sky.shared.westernView(chart: chart, year: Int32(year), month: Int32(profile.birthMonth), day: Int32(profile.birthDay))
        func real(_ c: NatalChartData, _ name: String) -> Double? {
            guard let p = c.planets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
                  p.longitude != 0, p.longitude.isFinite else { return nil }
            return ChartMath.norm360(p.longitude)
        }
        if let sid = real(chart, "Sun"), let trop = real(western, "Sun") {
            f.ayanamsa = ChartMath.norm360(trop - sid)
        } else if let jd = f.jd {
            f.ayanamsa = ChartMath.lahiriAyanamsaDeg(jd)
        }
        func placement(_ point: RevealPoint, _ tropical: Double?, _ sidereal: Double?) -> RevealPlacement? {
            guard let tropical else { return nil }
            return RevealPlacement(point: point, longitude: tropical, westernSign: ChartMath.signOf(tropical), vedicSign: sidereal.map { ChartMath.signOf($0) })
        }
        let chartAsc = f.exactMoment ? real(western, "Ascendant") : nil
        let ascTropical = f.exactMoment ? (chartAsc ?? f.ascendantComputed) : nil
        f.ascendantTropical = ascTropical
        let ascSidereal = f.exactMoment ? (real(chart, "Ascendant") ?? ascTropical.flatMap { t in f.ayanamsa.map { ChartMath.norm360(t - $0) } }) : nil
        if let chartAsc, let computed = f.ascendantComputed {
            f.ascendantFormulaAgrees = ChartMath.separation(chartAsc, computed) <= 1
        }
        func confirmed(_ point: RevealPoint) -> RevealPlacement? {
            let tropical = real(western, point.label)
            let sidereal = real(chart, point.label)
            if f.exactMoment { return placement(point, tropical, sidereal) }
            guard zone != nil, let interval = calendar.dateInterval(of: .day, for: local) else { return nil }
            let engine = PlanetaryTransitEngine.shared
            let startJD = engine.julianDay(epochMs: Int64(interval.start.timeIntervalSince1970 * 1000))
            let endJD = engine.julianDay(epochMs: Int64(interval.end.timeIntervalSince1970 * 1000) - 1)
            guard let start = engine.tropicalLongitudeOf(name: point.label, jd: startJD)?.doubleValue,
                  let end = engine.tropicalLongitudeOf(name: point.label, jd: endJD)?.doubleValue else { return nil }
            func stable(_ value: Double?, _ first: Double, _ last: Double) -> Double? {
                guard let value, ChartMath.signIndex(value) == ChartMath.signIndex(first),
                      ChartMath.signIndex(value) == ChartMath.signIndex(last) else { return nil }
                return value
            }
            return placement(point, stable(tropical, start, end),
                stable(sidereal, start - engine.ayanamsaAt(jd: startJD), end - engine.ayanamsaAt(jd: endJD)))
        }
        f.rising = placement(.rising, ascTropical, ascSidereal)
        f.moon = confirmed(.moon)
        f.sun = confirmed(.sun)
        return f
    }
}

// MARK: - The film's working, line by line (Android: ChartRevealFilm.kt ledgers)

/// One line of working: an expression typed left to right, then its value.
struct LedgerLine: Identifiable {
    let label: String
    var value = ""
    var at: Double = 0
    var typeMs: Double = 380
    var rollFrom: String?
    var rollMs: Double = 700
    var ruleAbove = false
    var emphasis = false
    var id: String { label + "\(at)" }
}

enum RevealLedgers {
    private static func deg(_ v: Double, _ p: Int) -> String { ChartMath.fixed(v, p) + "°" }
    private static func signed(_ v: Double, _ p: Int) -> String { (v >= 0 ? "+" : "") + ChartMath.fixed(v, p) }
    private static func signed(_ v: Int) -> String { v < 0 ? "−\(-v)" : "+\(v)" }

    /// Digits spin and settle left to right into `to`; signs and units never flicker.
    static func rollDigits(from: String, to: String, t: Double) -> String {
        if t >= 1 { return to }
        let toParts = to.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let fromParts = from.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let toInt = toParts[0], toFrac = toParts.count > 1 ? toParts[1] : ""
        let fromInt = fromParts[0], fromFrac = fromParts.count > 1 ? fromParts[1] : ""
        let padded = String(repeating: "0", count: max(0, toInt.count - fromInt.count)) + fromInt
        var aligned = String(padded.suffix(toInt.count))
        if to.contains(".") {
            aligned += "." + String((fromFrac + String(repeating: "0", count: toFrac.count)).prefix(toFrac.count))
        }
        let alignedChars = Array(aligned)
        let chars = Array(to)
        let n = chars.count
        return String(chars.enumerated().map { i, ch in
            let settleAt = 0.35 + 0.6 * Double(i) / Double(max(n - 1, 1))
            guard ch.isASCII, ch.isNumber, t < settleAt else { return ch }
            let base = i < alignedChars.count ? (alignedChars[i].wholeNumberValue ?? 0) : 0
            return Character("\((base + Int(t * 24) + i * 3) % 10)")
        })
    }

    static func coordinates(_ f: ChartRevealFacts) -> [LedgerLine] {
        let place = f.placeLabel.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.prefix(2).joined(separator: ", ")
        var lines = [LedgerLine(label: "Place", value: place.isEmpty ? f.placeShort : place, at: 400)]
        guard let offset = f.utcOffset else { return lines }
        lines.append(LedgerLine(label: "Clock offset on that date", value: "UTC \(offset)", at: 2200))
        // Only a birth time the reader gave is ever written out.
        if f.knownTime, let utc = f.utc {
            let sameDay = f.birthDay.map { $0.year == utc.year && $0.month == utc.month && $0.day == utc.day } ?? true
            var time = String(format: "%02d:%02d UT", utc.hour, utc.minute)
            if !sameDay, let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: utc.year, month: utc.month, day: utc.day)) {
                time += ", " + date.formatted(date: .abbreviated, time: .omitted)
            }
            lines.append(LedgerLine(label: "Birth moment in UT", value: time, at: 2700, emphasis: true))
        }
        return lines
    }

    static func days(_ f: ChartRevealFacts) -> [LedgerLine] {
        guard let j = f.julian else { return [] }
        var dateDigits: String?
        if let utc = f.utc {
            let frac = ChartMath.fixed(j.day - Double(utc.day), 5).split(separator: ".").last.map(String.init) ?? "00000"
            dateDigits = String(format: "%04d%02d%02d.", utc.year, utc.month, utc.day) + frac
        }
        return [
            LedgerLine(label: j.shifted ? "Y, M   (Jan, Feb count as 13, 14)" : "Y, M", value: "\(j.year), \(j.month)", at: 900),
            LedgerLine(label: "D   day + fraction, UT", value: ChartMath.fixed(j.day, 5), at: 1350),
            LedgerLine(label: "⌊365.25 (Y + 4716)⌋", value: "\(j.yearTerm)", at: 1800, rollFrom: "0", rollMs: 500),
            LedgerLine(label: "⌊30.6001 (M + 1)⌋", value: "\(j.monthTerm)", at: 2250),
            LedgerLine(label: "B = 2 − A + ⌊A ÷ 4⌋", value: signed(j.b), at: 2700),
            LedgerLine(label: "− 1524.5", value: "−1524.5", at: 3150),
            LedgerLine(label: "JD", value: ChartMath.fixed(j.jd, 5), at: 3600, typeMs: 160, rollFrom: dateDigits, rollMs: 900, ruleAbove: true, emphasis: true),
        ]
    }

    static func turn(_ f: ChartRevealFacts) -> [LedgerLine] {
        guard let d = f.daysFromJ2000 else { return [] }
        guard f.knownTime, let gmst = f.gmst, let lst = f.lst, let lon = f.longitude else {
            return [
                LedgerLine(label: "D = JD − 2451545.0", value: ChartMath.fixed(d, 5), at: 500),
                LedgerLine(label: "The sky turns, per day", value: "360.98565°", at: 900),
                LedgerLine(label: "Hour of birth", value: "not given", at: 1500),
            ]
        }
        return [
            LedgerLine(label: "D = JD − 2451545.0", value: ChartMath.fixed(d, 5), at: 500),
            LedgerLine(label: "GMST ≈ 280.4606 + 360.98565 · D", value: deg(gmst, 4), at: 900, typeMs: 500, rollFrom: "000.0000", rollMs: 1500),
            LedgerLine(label: lon >= 0 ? "+ east longitude" : "+ longitude (west is −)", value: signed(lon, 4) + "°", at: 2600),
            LedgerLine(label: "θ = LST, local sidereal time", value: deg(lst, 4), at: 3600, ruleAbove: true, emphasis: true),
        ]
    }

    static func horizon(_ f: ChartRevealFacts) -> [LedgerLine] {
        guard let eps = f.obliquity else { return [] }
        let epsLine = LedgerLine(label: "ε = 23.4393 − 0.0000004 · D", value: deg(eps, 4), at: 800)
        guard f.knownTime, let asc = f.ascendantTropical, let lat = f.latitude else {
            var lines = [epsLine]
            if let s = f.sun { lines.append(LedgerLine(label: "Sun sign across the birth date", value: s.sign, at: 3000)) }
            if let m = f.moon { lines.append(LedgerLine(label: "Moon sign across the birth date", value: m.sign, at: 3250)) }
            return lines
        }
        var lines = [epsLine, LedgerLine(label: "φ, latitude", value: signed(lat, 4) + "°", at: 1600)]
        if f.ascendantFormulaAgrees, f.ascendantComputed != nil {
            lines.append(LedgerLine(label: "ASC = atan2( cos θ,", at: 2400, typeMs: 300))
            lines.append(LedgerLine(label: "   −(sin θ·cos ε + tan φ·sin ε) )", value: deg(asc, 2), at: 2700, rollFrom: "000.00", emphasis: true))
        } else {
            lines.append(LedgerLine(label: "ASC, from your cast chart", value: deg(asc, 2), at: 2700, emphasis: true))
        }
        if let s = f.sun { lines.append(LedgerLine(label: "Sun", value: deg(s.longitude, 2), at: 3000)) }
        if let m = f.moon { lines.append(LedgerLine(label: "Moon", value: deg(m.longitude, 2), at: 3250)) }
        return lines
    }
}
