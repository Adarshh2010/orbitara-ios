import Foundation
import OrbitaraCore

/// How long the Moon stays in its sign (Android: SkyToday.moon and untilPhrase): the sign it is
/// in, and the minute it leaves.
enum MoonStay {
    struct Stay: Equatable { let sign: String; let leaves: Date; let nextSign: String }

    private static let signs = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
                                "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]
    @MainActor private static var cached: (hour: Int64, stay: Stay?)?

    @MainActor static func current(now: Date = .now) -> Stay? {
        let hour = Int64(now.timeIntervalSince1970 / 3600)
        if let cached, cached.hour == hour, cached.stay.map({ $0.leaves > now }) ?? true { return cached.stay }
        let stay = calculate(now: now)
        cached = (hour, stay)
        return stay
    }

    private static func calculate(now: Date) -> Stay? {
        let engine = PlanetaryTransitEngine.shared
        func sign(_ jd: Double) -> Int? {
            guard let lon = engine.tropicalLongitudes(jd: jd)["Moon"]?.doubleValue, lon.isFinite else { return nil }
            return min(max(Int(((lon.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) / 30), 0), 11)
        }
        let jd0 = engine.julianDay(epochMs: Int64(now.timeIntervalSince1970 * 1000))
        guard let s0 = sign(jd0) else { return nil }
        // Two hours at a time (the Moon crosses a sign in about 2.5 days), then halve the gap.
        var lo = jd0, hi = jd0, found = false
        for step in 1...40 {
            hi = jd0 + Double(step) * (2.0 / 24.0)
            if sign(hi) != s0 { found = true; break }
            lo = hi
        }
        guard found else { return nil }
        for _ in 0..<24 {
            let mid = (lo + hi) / 2
            if sign(mid) == s0 { lo = mid } else { hi = mid }
        }
        let leaves = Date(timeIntervalSince1970: (hi - 2_440_587.5) * 86_400)
        return Stay(sign: signs[s0], leaves: leaves, nextSign: signs[(s0 + 1) % 12])
    }

    /// "until 4:12 PM tomorrow", "until 9:40 PM tonight", "until Thursday, 6:05 AM". A no-break
    /// space keeps "2:55 PM" on one line when the sentence wraps.
    static func untilPhrase(_ leaves: Date, now: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        let time = formatter.string(from: leaves).replacingOccurrences(of: " ", with: "\u{00A0}")
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: leaves)).day ?? 0
        switch days {
        case 0: return calendar.component(.hour, from: leaves) >= 18 ? "until \(time) tonight" : "until \(time) today"
        case 1: return "until \(time) tomorrow"
        default:
            formatter.dateFormat = "EEEE"
            return "until \(formatter.string(from: leaves)), \(time)"
        }
    }
}
