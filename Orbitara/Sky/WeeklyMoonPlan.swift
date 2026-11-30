import Foundation

/// A local calendar date is one slot in the forecast, even when a clock change alters its length.
nonisolated struct WeeklyMoonPlan: Equatable, Sendable {
    struct Day: Identifiable, Equatable, Sendable {
        let date: Date
        let sign: Int
        let house: Int?

        var id: Date { date }
    }

    struct Period: Identifiable, Equatable, Sendable {
        let first: Day
        var last: Day

        var id: Date { first.date }
    }

    let start: Date
    let zone: TimeZone

    init(now: Date, zone: TimeZone) {
        self.zone = zone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        start = calendar.startOfDay(for: now)
    }

    func days(rising: Int?, signAt: (Date) -> Int?) -> [Day] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let rising = rising.flatMap { (0..<12).contains($0) ? $0 : nil }
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start),
                  let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date),
                  calendar.isDate(noon, inSameDayAs: date),
                  let sign = signAt(noon), (0..<12).contains(sign) else { return nil }
            return Day(date: noon, sign: sign, house: rising.map { (sign - $0 + 12) % 12 + 1 })
        }
    }

    func periodQuestion(_ period: Period, signName: String, houseName: String?, theme: String?) -> String {
        let first = localDate(period.first.date)
        let last = localDate(period.last.date)
        let dates = first == last ? "on \(first)" : "on each date from \(first) to \(last)"
        let house = houseName.map { " in the \($0) house of my chart" } ?? ""
        let focus = theme.map { " The forecast describes this house as “\($0)”." } ?? ""
        return "My weekly forecast shows the sidereal Moon in \(signName)\(house) at local noon \(dates) (\(zone.identifier)).\(focus) What could that bring into focus for me?"
    }

    func weekQuestion(lead: String?) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let highlight = lead.map { "My weekly forecast highlights “\($0)”. " } ?? ""
        return "\(highlight)What deserves my attention in my chart from \(localDate(start)) to \(localDate(end)) (\(zone.identifier))?"
    }

    private func localDate(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: zone).year().month().day().dateSeparator(.dash))
    }

    func periods(_ days: [Day]) -> [Period] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var periods: [Period] = []
        for day in days {
            if let last = periods.last?.last, last.sign == day.sign,
               calendar.date(byAdding: .day, value: 1, to: last.date) == day.date {
                periods[periods.count - 1].last = day
            } else {
                periods.append(Period(first: day, last: day))
            }
        }
        return periods
    }
}
