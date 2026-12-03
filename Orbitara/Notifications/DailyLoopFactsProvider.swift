import Foundation

/// Captures one owned local day. It reads injected facts; it never fetches cloud data or
/// schedules notifications. A snapshot remains usable only in its original account/context.
@MainActor final class DailyLoopFactsProvider {
    struct Identity: Equatable {
        let owner: String
        let lease: ProfileSessionLease
        let profile: UserProfile
        let basis: String?
        let configuration: Int
        let zoneID: String
    }
    struct Reading {
        let day: String
        let sign: String
        let headline: String
        let color: String
        let number: Int
        var general = false
    }
    struct Local {
        let owner: String
        var person: String?
        var streak = 0
        var journalDates: [Date] = []
        var lastOpen: Date?
        var recentQuestion: DailyLoopContent.Question?
        var openQuestion: String?
        var engagement: [DailyLoopPolicy.Beat: DailyLoopPolicy.Engagement] = [:]
        var yesterday = Set<DailyLoopPolicy.Beat>()
        var signalHistory: DailyLoopSignalRecord?
    }
    struct Shared {
        var stories: [DailyLoopContent.SignStory] = []
        var read: DailyLoopContent.Read?
        var curiosity: String?
        var eventToday: DailyLoopContent.Event?
        var eventTomorrow: DailyLoopContent.Event?
        var practice: String?
        var notice: DailyLoopContent.Notice?
        var enabled = Set(DailyLoopPolicy.Beat.allCases)
    }
    struct Sky {
        var moon: String?
        var incomingMoon: String?
        var moonChanges = false
        var tension: String?
    }
    struct Sources {
        var identity: @MainActor () -> Identity?
        var chart: @MainActor (UserProfile) async -> ChartSnapshot?
        var sign: @MainActor (Identity, ChartSnapshot?) -> String?
        var sunSign: @MainActor (UserProfile, ChartSnapshot?) -> String
        var reading: @MainActor (String, String) -> Reading?
        var local: @MainActor (Identity) -> Local?
        var shared: @MainActor (Identity, ChartSnapshot?, DateInterval, String, Date) -> Shared
        var sky: @MainActor (Date, DateInterval) -> Sky
        var clock: @MainActor () -> Date = { Date() }
    }
    @MainActor struct Snapshot {
        let identity: Identity
        let dayKey: String
        let interval: DateInterval
        let selectedSign: String
        private let day: DailyLoopPolicy.Day
        private let base: DailyLoopContent.Facts
        private let local: Local
        private let enabled: Set<DailyLoopPolicy.Beat>
        private let now: Date
        private let current: @MainActor () -> Bool
        private let sky: @MainActor (Date, DateInterval) -> Sky

        fileprivate init(identity: Identity, dayKey: String, interval: DateInterval, selectedSign: String,
                         day: DailyLoopPolicy.Day, base: DailyLoopContent.Facts, local: Local,
                         enabled: Set<DailyLoopPolicy.Beat>, now: Date,
                         current: @escaping @MainActor () -> Bool, sky: @escaping @MainActor (Date, DateInterval) -> Sky) {
            self.identity = identity; self.dayKey = dayKey; self.interval = interval; self.selectedSign = selectedSign
            self.day = day; self.base = base; self.local = local; self.enabled = enabled; self.now = now
            self.current = current; self.sky = sky
        }
        var isCurrent: Bool { !Task.isCancelled && current() }
        func facts(for beat: DailyLoopPolicy.Beat, at instant: Date) -> DailyLoopContent.Facts? {
            guard isCurrent, instant >= interval.start, instant < interval.end else { return nil }
            let value = render(beat: beat, at: instant, positions: sky(instant, interval))
            return isCurrent ? value : nil
        }
        private func render(beat: DailyLoopPolicy.Beat, at instant: Date, positions: Sky) -> DailyLoopContent.Facts {
            var value = base
            // Sky's ingress headline names the actual incoming sign. Other beats describe the
            // Moon at their own display moment; a 9am sign is not reused for every slot.
            value.moonSign = beat == .sky && positions.moonChanges ? positions.incomingMoon : positions.moon
            value.moonChangesSignToday = positions.moonChanges && positions.incomingMoon != nil
            value.tension = positions.tension
            if let history = local.signalHistory {
                value.recentQuestion = history.recentQuestion(now: instant)
                value.openQuestion = history.followUp(now: instant)
            }
            value.daysAway = max(0, Int(max(now, instant).timeIntervalSince(lastOpenReference) / 86_400))
            return value
        }
        private var lastOpenReference: Date {
            guard let last = local.lastOpen, (0...253_402_300_799).contains(last.timeIntervalSince1970) else { return now }
            return min(last, now)
        }
        func candidates(for beat: DailyLoopPolicy.Beat, at instant: Date) -> [DailyLoopContent.Candidate] {
            guard enabled.contains(beat), let facts = facts(for: beat, at: instant) else { return [] }
            return DailyLoopContent.candidates(beat, facts: facts)
        }
        func context(frequency: DailyLoopPolicy.Frequency, preferredMorning: Int = 480, preferredEvening: Int = 1080,
                     typicalMorningHour: Int? = nil, typicalEveningHour: Int? = nil) -> DailyLoopPolicy.Context? {
            guard isCurrent, let zone = TimeZone(identifier: identity.zoneID) else { return nil }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
            guard let afternoon = calendar.date(bySettingHour: 14, minute: 50, second: 0, of: interval.start) else { return nil }
            let positions = sky(afternoon, interval), facts = render(beat: .sky, at: afternoon, positions: positions)
            var result = DailyLoopPolicy.Context(day: day, firstName: base.firstName)
            // A future local plan cannot run Android's alarm-time inactivity check. Forecast the
            // day's strictest inactivity budget; a new app visit will prepare a fresh snapshot.
            let budgetInstant = interval.contains(now) ? now : interval.end.addingTimeInterval(-1)
            result.frequency = frequency; result.daysAway = render(beat: .sky, at: budgetInstant, positions: positions).daysAway
            result.hasPerson = base.person != nil; result.hasOpenQuestion = facts.openQuestion != nil
            result.hasRecentQuestion = facts.recentQuestion != nil; result.eventToday = base.eventToday != nil
            result.eventTomorrow = base.eventTomorrow != nil; result.tension = facts.tension != nil
            result.streak = base.streak
            let reference = interval.contains(now) ? now : afternoon
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: reference)!
            result.recentJournal = local.journalDates.contains { $0 > weekAgo && $0 <= now }
            result.engagement = local.engagement; result.yesterday = local.yesterday
            if let history = local.signalHistory,
               let yesterday = calendar.date(byAdding: .day, value: -1, to: interval.start) {
                result.yesterday = Set(history.receipts.filter { calendar.isDate($0.at, inSameDayAs: yesterday) }.map(\.beat))
            }
            result.preferredMorning = preferredMorning; result.preferredEvening = preferredEvening
            result.typicalMorningHour = typicalMorningHour; result.typicalEveningHour = typicalEveningHour
            result.eligible = Set(DailyLoopPolicy.Beat.allCases.filter {
                enabled.contains($0) && !DailyLoopContent.candidates($0, facts: render(beat: $0, at: afternoon, positions: positions)).isEmpty
            })
            result.tarotEnabled = enabled.contains(.card)
            return isCurrent ? result : nil
        }
    }
    private let sources: Sources
    init(sources: Sources) { self.sources = sources }

    func prepare(dayContaining date: Date, now: Date = .now,
                 privacy: DailyLoopContent.Privacy = .discreet) async -> Snapshot? {
        guard !Task.isCancelled, let identity = sources.identity(), !identity.owner.isEmpty,
              identity.owner == identity.lease.owner, let zone = TimeZone(identifier: identity.zoneID),
              Self.validBirthDate(identity.profile),
              (0...253_402_300_799).contains(date.timeIntervalSince1970),
              (0...253_402_300_799).contains(now.timeIntervalSince1970) else { return nil }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        guard let interval = calendar.dateInterval(of: .day, for: date),
              let horizon = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now)),
              interval.start >= calendar.startOfDay(for: now), interval.start < horizon else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: interval.start)
        guard let year = parts.year, let month = parts.month, let date = parts.day,
              let day = DailyLoopPolicy.Day(year: year, month: month, day: date) else { return nil }
        let key = String(format: "%04d-%02d-%02d", year, month, date)
        let captureDay = Self.dateKey(now, zone: zone)
        let chart = await sources.chart(identity.profile)
        guard current(identity), let sign = sources.sign(identity, chart), !sign.isEmpty,
              let local = sources.local(identity), local.owner == identity.owner else { return nil }
        let shared = sources.shared(identity, chart, interval, sign, now)
        var facts = DailyLoopContent.Facts(day: day)
        facts.firstName = Self.firstName(identity.profile.name, max: 20)
        facts.sign = sign; facts.person = local.person.flatMap { Self.firstName($0, max: 40) }
        facts.streak = max(0, local.streak); facts.recentQuestion = local.recentQuestion; facts.openQuestion = local.openQuestion
        facts.privacy = privacy; facts.signStories = shared.stories; facts.read = shared.read; facts.curiosity = shared.curiosity
        facts.eventToday = shared.eventToday; facts.eventTomorrow = shared.eventTomorrow
        facts.notice = shared.notice
        let reference = max(now, interval.start)
        let lastOpen = local.lastOpen.flatMap { (0...253_402_300_799).contains($0.timeIntervalSince1970) ? min($0, now) : nil } ?? now
        facts.daysAway = max(0, Int(reference.timeIntervalSince(lastOpen) / 86_400))
        // DailyPracticeStore only resolves today's actual choice. A future plan never borrows it.
        facts.practice = key == Self.dateKey(now, zone: zone) ? shared.practice : nil
        func publishedReading(for sign: String) -> Reading? {
            guard let reading = sources.reading(sign, key), !reading.general,
                  reading.day == key, reading.sign.caseInsensitiveCompare(sign) == .orderedSame else { return nil }
            return reading
        }
        let reading = publishedReading(for: sign)
        facts.headline = reading?.headline
        let sun = sources.sunSign(identity.profile, chart)
        let picks = sign.caseInsensitiveCompare(sun) == .orderedSame ? reading : publishedReading(for: sun)
        if let picks {
            facts.luckyColor = picks.color
            facts.luckyNumber = (1...9).contains(picks.number) ? picks.number : nil
        }
        guard current(identity) else { return nil }
        let identitySource = sources.identity, clockSource = sources.clock
        let snapshot = Snapshot(identity: identity, dayKey: key, interval: interval, selectedSign: sign, day: day,
                        base: facts, local: local, enabled: shared.enabled, now: now,
                        current: {
                            guard identitySource() == identity else { return false }
                            let clock = clockSource()
                            return (0...253_402_300_799).contains(clock.timeIntervalSince1970) && clock >= now && Self.dateKey(clock, zone: zone) == captureDay
                        }, sky: sources.sky)
        return snapshot.isCurrent ? snapshot : nil
    }
    private func current(_ identity: Identity) -> Bool { !Task.isCancelled && sources.identity() == identity }
    private static func firstName(_ text: String, max limit: Int) -> String? {
        guard let first = text.split(whereSeparator: \.isWhitespace).first, first.utf16.count <= limit else { return nil }
        return String(first)
    }
    private static func validBirthDate(_ profile: UserProfile) -> Bool {
        guard let year = Int(profile.birthYear), (1...9999).contains(year) else { return false }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = calendar.date(from: DateComponents(year: year, month: profile.birthMonth, day: profile.birthDay)) else { return false }
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return p.year == year && p.month == profile.birthMonth && p.day == profile.birthDay
    }
    static func dateKey(_ date: Date, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }
}
