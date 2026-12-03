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

    /// The sign the Moon moves into after noon on [day], or nil when it stays where it is.
    func laterSign(_ day: Day, signAt: (Date) -> Int?) -> Int? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day.date)),
              let sign = signAt(next.addingTimeInterval(-60)), (0..<12).contains(sign), sign != day.sign else { return nil }
        return sign
    }

    // Reads like a person typed it: it shows in the chat as the reader's own question (Android:
    // WeeklyMoonPlan.kt). Dates are local days; the Moon was sampled at local noon only.
    func periodQuestion(_ period: Period, signName: String, houseName: String?, theme: String?) -> String {
        let first = localDate(period.first.date)
        let last = localDate(period.last.date)
        let dates = first == last ? "on \(first)" : "from \(first) to \(last)"
        let house = houseName.map { " in my \($0) house" } ?? ""
        let focus = theme.map { " The forecast says that part of my chart is about “\($0)”." } ?? ""
        return "The Moon is in \(signName) (Vedic)\(house) \(dates).\(focus) What could that bring up for me?"
    }

    /// A day's own question for Ask, written like a person typed it (Android: WeeklyMoonPlan.dayQuestion).
    func dayQuestion(_ day: Day, signName: String, houseName: String?) -> String {
        let house = houseName.map { " in my \($0) house" } ?? ""
        return "The Moon is in \(signName) (Vedic)\(house) on \(localDate(day.date)). What will that day be like for me, and what is it good for?"
    }

    func weekQuestion(lead: String?) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let highlight = lead.map { "This week's forecast highlights “\($0)”. " } ?? ""
        return "\(highlight)What should I pay attention to from \(localDate(start)) to \(localDate(end))?"
    }

    private func localDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = zone
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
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
