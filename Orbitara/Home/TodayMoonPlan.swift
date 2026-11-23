import Foundation

/// Both Today and its history sample at 9 p.m. in the same local calendar.
nonisolated struct TodayMoonPlan: Equatable, Sendable {
    let day: Date
    let zone: TimeZone
    let horizon: SkyHorizon?

    init(now: Date, zone: TimeZone, horizon: SkyHorizon?) {
        self.zone = zone
        self.horizon = horizon
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        day = calendar.startOfDay(for: now)
    }

    func evening(nightsAgo: Int) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let date = calendar.date(byAdding: .day, value: -nightsAgo, to: day),
              let evening = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: date),
              calendar.isDate(evening, inSameDayAs: date) else { return nil }
        return evening
    }
}
