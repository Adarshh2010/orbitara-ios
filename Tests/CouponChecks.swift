import Foundation

/// The coupon rules shared with Android's CouponsTest: eligibility, the entry coupon pick, the
/// clocks' words and when the NEW15 note is placed.
@main enum CouponChecks {
    static func main() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let created = now.addingTimeInterval(-10 * 3600)
        let new15 = Coupons.byCode("new15")!
        precondition(Coupons.eligibility(new15, createdAt: created, hadPro: false, now: now).endsAt == created.addingTimeInterval(48 * 3600))
        precondition(!Coupons.eligibility(new15, createdAt: now.addingTimeInterval(-49 * 3600), hadPro: false, now: now).ok)
        precondition(!Coupons.eligibility(new15, createdAt: nil, hadPro: false, now: now).ok)
        precondition(!Coupons.eligibility(Coupons.byCode("FIRST10")!, createdAt: created, hadPro: true, now: now).ok)
        precondition(Coupons.eligibility(Coupons.byCode("COMEBACK10")!, createdAt: created, hadPro: true, now: now).ok)
        precondition(Coupons.eligibility(Coupons.byCode("ORB5")!, createdAt: nil, hadPro: true, now: now).ok)
        precondition(Coupons.byCode("NOPE") == nil && Coupons.byCode("  orb5 ")?.code == "ORB5")
        precondition(Coupons.sameOffer("annual_15off", "annual-15off") && !Coupons.sameOffer("annual-10off", "annual-15off"))
        precondition(Coupons.catalogue.filter(\.topTierOnly).map(\.code) == ["NEW15", "FIRST10", "COMEBACK10"])
        precondition(Coupons.topTierStorefronts.count == 41 && Coupons.topTierStorefronts.contains("IND"))

        // New reader: NEW15 with its clock first. Lapsed: COMEBACK10. Cheaper tier or Pro: nothing.
        let all: Set<String> = ["NEW15", "FIRST10", "COMEBACK10", "MONTH10", "ORB5"]
        precondition(EntryCoupon.pick(offered: all, createdAt: created, hadPro: false, premium: false, now: now)?.code == "NEW15")
        precondition(EntryCoupon.pick(offered: all, createdAt: created, hadPro: true, premium: false, now: now)?.line == "NEW15 takes 15% off your first year")
        precondition(EntryCoupon.pick(offered: all, createdAt: now.addingTimeInterval(-60 * 3600), hadPro: true, premium: false, now: now)?.line == "COMEBACK10 takes 10% off a new year")
        precondition(EntryCoupon.pick(offered: ["MONTH10", "ORB5"], createdAt: created, hadPro: false, premium: false, now: now) == nil)
        precondition(EntryCoupon.pick(offered: all, createdAt: created, hadPro: false, premium: true, now: now) == nil)

        let ends = now.addingTimeInterval(31 * 3600 + 41 * 60 + 59)
        precondition(Coupons.endsIn(ends, now: now) == "Ends in 31h 41m 59s")
        precondition(Coupons.timeLeft(ends, now: now) == "31h 41m")
        precondition(Coupons.timeLeft(now.addingTimeInterval(125), now: now) == "2m")
        precondition(Coupons.endedNote("NEW15") == "NEW15 has ended, so the plan is back to its full price.")

        // The note: six hours before, kept between 12:00 and 21:00, never under an hour before the end.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))!
        }
        let start = at(1, 8)
        precondition(Coupons.noticeAt(endsAt: at(3, 21), now: start, calendar: calendar) == at(3, 15))
        precondition(Coupons.noticeAt(endsAt: at(4, 4), now: start, calendar: calendar) == at(3, 20, 30), "late night moves to 20:30")
        precondition(Coupons.noticeAt(endsAt: at(3, 15), now: start, calendar: calendar) == at(2, 20, 30), "a morning slot moves to the evening before")
        precondition(Coupons.noticeAt(endsAt: at(1, 10), now: start, calendar: calendar) == nil)
        for hour in 0 ..< 24 {
            if let fire = Coupons.noticeAt(endsAt: at(3, hour), now: start, calendar: calendar) {
                let h = calendar.component(.hour, from: fire)
                precondition((12 ..< 21).contains(h), "hour \(hour) placed at \(h)")
            }
        }
        print("Coupon rules: eligibility, entry coupon, clocks and the NEW15 note all hold.")
    }
}
