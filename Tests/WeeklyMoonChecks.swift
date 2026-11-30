import Foundation

@main enum WeeklyMoonChecks {
    static func main() {
        let zone = TimeZone(identifier: "America/New_York")!
        let now = ISO8601DateFormatter().date(from: "2027-03-13T23:00:00Z")!
        let plan = WeeklyMoonPlan(now: now, zone: zone)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let sample = [11, 11, 0, 0, 0, 1, 1]
        let days = plan.days(rising: 0) { noon in
            precondition(calendar.component(.hour, from: noon) == 12)
            return sample[calendar.component(.day, from: noon) - 13]
        }
        precondition(days.count == 7)
        precondition(days.map(\.house) == [12, 12, 1, 1, 1, 2, 2])
        precondition(days[1].date.timeIntervalSince(days[0].date) == 23 * 3_600)
        precondition(plan.periods(days).map(\.last.date) == [days[1].date, days[4].date, days[6].date])
        let period = plan.periods(days)[0]
        let question = plan.periodQuestion(period, signName: "Pisces", houseName: "12th", theme: "rest, endings and your inner life")
        precondition(question == "My weekly forecast shows the sidereal Moon in Pisces in the 12th house of my chart at local noon on each date from 2027-03-13 to 2027-03-14 (America/New_York). The forecast describes this house as “rest, endings and your inner life”. What could that bring into focus for me?")

        let incomplete = plan.days(rising: nil) { noon in
            calendar.component(.day, from: noon) == 15 ? nil : 2
        }
        precondition(incomplete.count == 6 && incomplete.allSatisfy { $0.house == nil })
        precondition(plan.periods(incomplete).count == 2, "A missing date must not be included in a dated range")
        let india = TimeZone(identifier: "Asia/Kolkata")!
        let newYear = ISO8601DateFormatter().date(from: "2026-12-31T20:00:00Z")!
        let next = WeeklyMoonPlan(now: newYear, zone: india)
        let day = next.days(rising: nil) { _ in 1 }[0]
        let noBirthTime = next.periodQuestion(.init(first: day, last: day), signName: "Taurus", houseName: nil, theme: nil)
        precondition(noBirthTime == "My weekly forecast shows the sidereal Moon in Taurus at local noon on 2027-01-01 (Asia/Kolkata). What could that bring into focus for me?")
        precondition(next.weekQuestion(lead: "Venus changes signs") == "My weekly forecast highlights “Venus changes signs”. What deserves my attention in my chart from 2027-01-01 to 2027-01-07 (Asia/Kolkata)?")
        print("Weekly Moon checks passed for local noon, daylight saving, houses, missing placements and dated Ask drafts.")
    }
}
