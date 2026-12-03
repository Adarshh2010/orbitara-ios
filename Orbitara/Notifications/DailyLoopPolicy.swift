import Foundation

/// Content-free planning policy ported from Android DailyLoop. Delivery, copy, permissions,
/// ownership and quiet-hour checks belong to the adapter; this type schedules nothing.
nonisolated enum DailyLoopPolicy {
    enum Frequency: String, Codable, CaseIterable, Sendable {
        case all, personalizedOnly, minimal, off
        var cap: Int { switch self { case .all: 3; case .personalizedOnly: 2; case .minimal: 1; case .off: 0 } }
    }
    enum Beat: String, Codable, CaseIterable, Sendable {
        case glance = "GLANCE", card = "CARD", sky = "SKY", person = "PERSON", askThread = "ASK_THREAD"
        case streak = "STREAK", journal = "JOURNAL", weekAhead = "WEEK_AHEAD", winBack = "WIN_BACK"
        case askHook = "ASK_HOOK", match = "MATCH", lucky = "LUCKY", practice = "PRACTICE"
        case selfNote = "SELF", tense = "TENSE", read = "READ"
        case notice = "NOTICE"
    }
    struct Day: Equatable, Sendable {
        let epochDay: Int64
        let dayOfYear: Int
        let sunday: Bool
        init?(year: Int, month: Int, day: Int) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            guard (1970...9999).contains(year), let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
                  calendar.component(.year, from: date) == year, calendar.component(.month, from: date) == month,
                  calendar.component(.day, from: date) == day,
                  let ordinal = calendar.ordinality(of: .day, in: .year, for: date) else { return nil }
            epochDay = Int64(floor(date.timeIntervalSince1970 / 86_400)); dayOfYear = ordinal
            sunday = calendar.component(.weekday, from: date) == 1
        }
    }
    struct Engagement: Equatable, Sendable {
        var sent: Int = 0
        var opened: Int = 0
    }
    struct Context: Sendable {
        let day: Day
        var firstName: String?
        var frequency = Frequency.all
        var daysAway = 0
        /// Adapter supplies categories/feature flags with valid copy and destinations only.
        var eligible = Set(Beat.allCases)
        var tarotEnabled = true
        var hasPerson = false
        var hasOpenQuestion = false
        var hasRecentQuestion = false
        var eventToday = false
        var eventTomorrow = false
        var tension = false
        var streak = 0
        var recentJournal = false
        var yesterday = Set<Beat>()
        var preferredMorning = 8 * 60
        var preferredEvening = 18 * 60
        var morningFollowsRoutine: Bool?
        var eveningFollowsRoutine: Bool?
        var typicalMorningHour: Int?
        var typicalEveningHour: Int?
        var engagement: [Beat: Engagement] = [:]
    }
    struct Item: Equatable, Sendable {
        let beat: Beat
        let minuteOfDay: Int
    }
    static func budget(frequency: Frequency, daysAway: Int, dayOfYear: Int) -> Int {
        guard frequency.cap > 0 else { return 0 }
        if daysAway >= 14 { return dayOfYear.isMultiple(of: 2) ? 1 : 0 }
        return daysAway >= 3 ? 1 : frequency.cap
    }
    private static let evening: [Beat] = [.weekAhead, .askThread, .sky, .tense, .person, .notice, .selfNote, .askHook, .match, .card, .read]

    static func plan(_ input: Context) -> [Item] {
        let cap = budget(frequency: input.frequency, daysAway: input.daysAway, dayOfYear: input.day.dayOfYear)
        guard cap > 0 else { return [] }
        let nameSeed = input.firstName.map(JavaLoopRandom.stringHash) ?? 7
        var random = JavaLoopRandom(seed: input.day.epochDay &* 31 &+ Int64(nameSeed))
        let times = slotTimes(input, random: &random)
        var used = Set<Beat>(), result: [Item] = []
        func available(_ beat: Beat) -> Bool {
            guard input.eligible.contains(beat) else { return false }
            switch beat {
            case .read: return input.daysAway < 7
            case .card: return input.tarotEnabled
            case .weekAhead: return input.day.sunday
            case .sky: return input.eventToday || input.eventTomorrow
            case .tense: return input.tension
            case .person: return input.hasPerson
            case .askThread: return input.hasOpenQuestion || input.hasRecentQuestion
            default: return true
            }
        }
        func reason(_ beat: Beat) -> Double {
            switch beat {
            case .weekAhead: 2
            case .sky: input.eventToday ? 1.2 : 0
            case .askThread: input.hasOpenQuestion ? 1 : 0
            case .tense: 0.8
            case .person: 0.5
            case .notice: 0.4
            default: 0
            }
        }
        func pick(_ pool: [Beat]) -> Beat? {
            let candidates = pool.filter { !used.contains($0) && available($0) }
            guard let first = candidates.first else { return nil }
            // Kotlin maxByOrNull does not call its selector for a singleton. Preserve the RNG
            // sequence for subsequent choices, rather than drawing a needless sample.
            var best = first
            if candidates.count > 1 {
                var bestScore = -Double.infinity
                for beat in candidates {
                    let stats = input.engagement[beat] ?? Engagement()
                    let score = random.sample(sent: stats.sent, opened: stats.opened) + reason(beat) - (input.yesterday.contains(beat) ? 0.2 : 0)
                    if score > bestScore { best = beat; bestScore = score }
                }
            }
            used.insert(best)
            return best
        }
        func add(_ beat: Beat?, _ time: Int) {
            guard let beat, result.count < cap,
                  result.allSatisfy({ abs($0.minuteOfDay - time) >= 90 }) else { return }
            result.append(Item(beat: beat, minuteOfDay: time)); used.insert(beat)
        }
        let morning: Beat = input.daysAway >= 3 ? .winBack : .glance
        if available(morning) { add(morning, times.morning) }
        add(pick(evening), times.evening)
        if let third = pick(evening.filter { reason($0) > 0 && $0 != .notice }) {
            add(third, third == .tense ? times.afternoon : times.midday)
        } else if (input.recentJournal || input.streak >= 3), available(.journal) {
            add(.journal, times.night)
        }
        return result.sorted { $0.minuteOfDay < $1.minuteOfDay }
    }

    private struct Times { let morning: Int; let midday: Int; let afternoon: Int; let evening: Int; let night: Int }
    private static func slotTimes(_ input: Context, random: inout JavaLoopRandom) -> Times {
        let learnedMorning = input.typicalMorningHour.flatMap { (6...11).contains($0) ? $0 * 60 - 20 : nil }
        let learnedEvening = input.typicalEveningHour.flatMap { (17...21).contains($0) ? $0 * 60 - 15 : nil }
        let usualMorning = min(645, max(415, min(learnedMorning ?? 420, 420))) + random.bounded(9) - 4
        let midday = 810 + random.bounded(17) - 8
        let afternoon = 890 + random.bounded(13) - 6
        let usualEvening = min(1160, max(1125, learnedEvening ?? 1140)) + random.bounded(17) - 8
        let morning = (input.morningFollowsRoutine ?? (input.preferredMorning == 480)) ? usualMorning : input.preferredMorning
        let evening = (input.eveningFollowsRoutine ?? (input.preferredEvening == 1080)) ? usualEvening : input.preferredEvening
        return Times(morning: morning, midday: midday, afternoon: afternoon, evening: evening, night: 1260 + random.bounded(5))
    }
}

/// Java's seeded generator and the actual Android beta/gamma sampling, so a shared day's
/// context and engagement history make the same choices. This is not a security random source.
nonisolated struct JavaLoopRandom {
    private var state: UInt64
    private var cachedGaussian: Double?
    init(seed: Int64) { state = (UInt64(bitPattern: seed) ^ 0x5DEECE66D) & ((1 << 48) - 1) }
    static func stringHash(_ text: String) -> Int32 {
        text.utf16.reduce(Int32(0)) { $0 &* 31 &+ Int32($1) }
    }
    private mutating func next(_ bits: Int) -> UInt64 {
        state = (state &* 0x5DEECE66D &+ 0xB) & ((1 << 48) - 1)
        return state >> (48 - bits)
    }
    mutating func bounded(_ bound: Int) -> Int {
        precondition(bound > 0 && bound <= Int(Int32.max))
        if bound & (bound - 1) == 0 { return Int((UInt64(bound) * next(31)) >> 31) }
        while true {
            let bits = Int(next(31)), value = bits % bound
            if bits - value + bound - 1 < (1 << 31) { return value }
        }
    }
    private mutating func double() -> Double { (Double(next(26)) * 134_217_728 + Double(next(27))) / 9_007_199_254_740_992 }
    private mutating func gaussian() -> Double {
        if let cached = cachedGaussian { cachedGaussian = nil; return cached }
        while true {
            let x = 2 * double() - 1, y = 2 * double() - 1, s = x * x + y * y
            guard s < 1, s != 0 else { continue }
            let multiplier = sqrt(-2 * log(s) / s)
            cachedGaussian = y * multiplier
            return x * multiplier
        }
    }
    private mutating func gamma(_ shape: Double) -> Double {
        let d = shape - 1 / 3.0, c = 1 / sqrt(9 * d)
        while true {
            var x: Double, v: Double
            repeat { x = gaussian(); v = 1 + c * x } while v <= 0
            v = v * v * v
            let u = double()
            if u < 1 - 0.0331 * x * x * x * x || log(u) < 0.5 * x * x + d * (1 - v + log(v)) { return d * v }
        }
    }
    mutating func sample(sent: Int, opened: Int) -> Double {
        let sent = max(0, sent), opened = min(max(0, opened), sent)
        let x = gamma(Double(opened) + 1), y = gamma(Double(sent - opened) + 1)
        return x + y == 0 ? 0.5 : x / (x + y)
    }
}
