import Foundation

/// Coupons, as a checkout shows them (Android: data/Coupons.kt): named codes, each a real App
/// Store promotional offer on the yearly or monthly plan. Applying one buys on that offer, so the
/// store charges exactly the lower price the page showed. A coupon whose offer the store does not
/// return for this account is left out entirely, so nothing is listed that checkout would not honour.
///
/// Every rule is real: NEW15 ends 48 hours after the account was made (the clocks and the "ends
/// soon" notification count down to that moment), FIRST10 is for accounts that never had Pro,
/// COMEBACK10 for those that did. One coupon at a time. NEW15, FIRST10 and COMEBACK10 run only in
/// India and the 40 top price countries, where the yearly price carries them (owner, 16 Dec 2026).
nonisolated enum Coupons {
    enum Rule: Equatable { case always, newToPro, backToPro, first48Hours }

    struct Coupon: Equatable {
        let code: String
        /// The promotional offer's identifier in App Store Connect (Play: the offer id).
        let offerId: String
        let productId: String
        let percent: Int
        let title: String
        let rule: Rule
        /// Only where the yearly price carries it: India and the top price tier.
        var topTierOnly = false
    }

    static let window: TimeInterval = 48 * 3600
    static let annualProduct = "orbitara_pro_annual"
    static let monthlyProduct = "orbitara_pro_monthly"

    static let catalogue: [Coupon] = [
        Coupon(code: "NEW15", offerId: "annual-15off", productId: annualProduct, percent: 15,
               title: "15% off your first year of Pro", rule: .first48Hours, topTierOnly: true),
        Coupon(code: "FIRST10", offerId: "annual-10off", productId: annualProduct, percent: 10,
               title: "10% off your first year of Pro", rule: .newToPro, topTierOnly: true),
        Coupon(code: "COMEBACK10", offerId: "annual-10off", productId: annualProduct, percent: 10,
               title: "10% off a new year of Pro", rule: .backToPro, topTierOnly: true),
        Coupon(code: "MONTH10", offerId: "monthly-10off", productId: monthlyProduct, percent: 10,
               title: "10% off your first month of Pro", rule: .always),
        Coupon(code: "ORB5", offerId: "annual-5off", productId: annualProduct, percent: 5,
               title: "5% off your first year of Pro", rule: .always),
    ]

    /// India and the 40 countries whose yearly went to the top price (App Store storefronts are
    /// ISO 3166 alpha-3), matching where Play runs annual-15off and annual-10off.
    static let topTierStorefronts: Set<String> = [
        "IND", "USA", "BMU", "VGB", "CYM", "KWT", "TCA", "BHR", "OMN", "GBR", "GIB",
        "AUT", "BEL", "FIN", "FRA", "IRL", "ITA", "MCO", "NLD", "ESP", "DEU", "LUX", "SMR", "VAT",
        "AUS", "CAN", "NZL", "CHE", "LIE", "DNK", "NOR", "SWE", "JPN", "KOR", "HKG", "MAC",
        "SGP", "ISR", "QAT", "SAU", "ARE",
    ]

    static func byCode(_ code: String?) -> Coupon? {
        guard let code = code?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty else { return nil }
        return catalogue.first { $0.code.caseInsensitiveCompare(code) == .orderedSame }
    }

    /// App Store Connect may name an offer "annual_15off" where Play says "annual-15off".
    static func sameOffer(_ identifier: String?, _ offerId: String) -> Bool {
        guard let identifier else { return false }
        let norm = { (s: String) in s.lowercased().replacingOccurrences(of: "_", with: "-") }
        return norm(identifier) == norm(offerId)
    }

    struct Eligibility: Equatable {
        let ok: Bool
        let reason: String?
        let endsAt: Date?
    }

    static func eligibility(_ coupon: Coupon, createdAt: Date?, hadPro: Bool, now: Date = .now) -> Eligibility {
        switch coupon.rule {
        case .always:
            return Eligibility(ok: true, reason: nil, endsAt: nil)
        case .newToPro:
            return hadPro ? Eligibility(ok: false, reason: "For readers new to Pro", endsAt: nil) : Eligibility(ok: true, reason: nil, endsAt: nil)
        case .backToPro:
            return hadPro ? Eligibility(ok: true, reason: nil, endsAt: nil) : Eligibility(ok: false, reason: "For readers coming back to Pro", endsAt: nil)
        case .first48Hours:
            guard let ends = createdAt?.addingTimeInterval(window) else {
                return Eligibility(ok: false, reason: "For your first 48 hours on Orbitara", endsAt: nil)
            }
            return now < ends ? Eligibility(ok: true, reason: nil, endsAt: ends)
                : Eligibility(ok: false, reason: "Ended. It was for your first 48 hours", endsAt: nil)
        }
    }

    /// "31h 42m", or with seconds "31h 42m 10s": what is left until the end.
    static func timeLeft(_ endsAt: Date, now: Date = .now, seconds: Bool = false) -> String {
        let left = max(0, Int(endsAt.timeIntervalSince(now)))
        let h = left / 3600, m = (left % 3600) / 60, s = left % 60
        if seconds { return "\(h)h \(m)m \(s)s" }
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    /// "Ends in 31h 41m 59s": every coupon clock in the app reads this way.
    static func endsIn(_ endsAt: Date, now: Date = .now) -> String { "Ends in \(timeLeft(endsAt, now: now, seconds: true))" }

    /// When the NEW15 note is posted for a coupon ending at [endsAt]: six hours before, moved back
    /// to the latest time between 12:00 and 21:00 that still leaves at least an hour. Nil when there
    /// is none (Android: CouponNotice.noticeAt).
    static func noticeAt(endsAt: Date, now: Date, calendar: Calendar = .current) -> Date? {
        var at = endsAt.addingTimeInterval(-6 * 3600)
        if calendar.component(.hour, from: at) >= 21 {
            at = calendar.date(bySettingHour: 20, minute: 30, second: 0, of: at) ?? at
        }
        if calendar.component(.hour, from: at) < 12, let dayBefore = calendar.date(byAdding: .day, value: -1, to: at) {
            at = calendar.date(bySettingHour: 20, minute: 30, second: 0, of: dayBefore) ?? at
        }
        return at > now && endsAt.timeIntervalSince(at) >= 3600 ? at : nil
    }

    /// What the Pro page says when an applied coupon has run out.
    static func endedNote(_ code: String) -> String { "\(code) has ended, so the plan is back to its full price." }
}

/// The coupon a Pro entry outside the Pro page carries (Today's row, Ask's out-of-questions and
/// Pro cards, Profile's plan row): a new reader's NEW15 with its clock, or COMEBACK10 for a reader
/// whose Pro ended. Nothing is applied: a tap opens Pro and the reader applies it themself.
nonisolated struct EntryCoupon: Equatable {
    let code: String
    let line: String
    var endsAt: Date? = nil

    func live(at now: Date) -> Bool { endsAt.map { $0 > now } ?? true }
    func clock(at now: Date) -> String? { endsAt.map { Coupons.endsIn($0, now: now) } }

    static func pick(offered: Set<String>, createdAt: Date?, hadPro: Bool, premium: Bool, now: Date = .now) -> EntryCoupon? {
        guard !premium else { return nil }
        func eligibility(_ code: String) -> Coupons.Eligibility? {
            guard offered.contains(code), let c = Coupons.byCode(code) else { return nil }
            let e = Coupons.eligibility(c, createdAt: createdAt, hadPro: hadPro, now: now)
            return e.ok ? e : nil
        }
        if let new = eligibility("NEW15") { return EntryCoupon(code: "NEW15", line: "NEW15 takes 15% off your first year", endsAt: new.endsAt) }
        if eligibility("COMEBACK10") != nil { return EntryCoupon(code: "COMEBACK10", line: "COMEBACK10 takes 10% off a new year") }
        return nil
    }
}

