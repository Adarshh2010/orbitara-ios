import Foundation
import Observation

/// One streak reward (Android: StreakMilestone). [questions] is what the wallet receives when
/// claimed; [perk] names a reward that unlocks something instead.
struct StreakMilestone: Identifiable, Hashable {
    let day: Int
    let title: String
    let questions: Int
    var perk: String?

    var id: Int { day }

    /// The text on the roadmap. Derived, so it can never contradict [questions].
    var rewardLabel: String {
        perk ?? (questions > 0 ? (questions <= 1 ? "+1 Question" : "+\(questions) Questions") : "Milestone reached")
    }
}

/// Days in a row the reader opened their reading (Android: data/StreakManager.kt, same rules).
///
/// A day kept adds one. A missed day is absorbed by a vacation hold, then by an earned freeze
/// (one per seven days kept, at most three banked); otherwise the run starts again at one, and a
/// lost run of three or more can be restored that day. The server counts days on its own clock
/// and pays milestones against that count, so a check-in is sent once a day and milestones are
/// claimed from the server, never granted here.
@Observable
final class StreakStore {
    static let shared = StreakStore()

    private(set) var current = 1
    private(set) var longest = 1
    private(set) var unlocked: Set<Int> = []
    private(set) var recoverable = 0
    private(set) var monthDays: Set<Int> = []
    private(set) var freezes = 0
    /// Freezes spent by the most recent gap, for the "a freeze covered you" line.
    private(set) var freezesJustUsed = 0
    private(set) var vacationUntil: Date?
    /// What happened to the last milestone claim.
    var claimNotice: String?

    var isOnVacation: Bool { vacationUntil.map { Calendar.current.startOfDay(for: .now) <= $0 } ?? false }

    static let restoreCost = 4
    static let maxFreezes = 3
    static let maxVacationDays = 30
    private static let minRecoverable = 3
    private static let freezeEarnedEvery = 7

    private let defaults: UserDefaults
    private var generation = UUID()
    private var checkInPending = false
    private var restoring = false
    private enum Key {
        static let lastActive = "orbitara.streak.lastActive"
        static let current = "orbitara.streak.current"
        static let longest = "orbitara.streak.longest"
        static let unlocked = "orbitara.streak.unlocked"
        static let recoverable = "orbitara.streak.recoverable"
        static let recoveryDeadline = "orbitara.streak.recoveryDeadline"
        static let monthKey = "orbitara.streak.monthKey"
        static let monthDays = "orbitara.streak.monthDays"
        static let freezes = "orbitara.streak.freezes"
        static let lastFreezeGrantAt = "orbitara.streak.lastFreezeGrantAt"
        static let vacationUntil = "orbitara.streak.vacationUntil"
        static let lastServerCheckIn = "orbitara.streak.lastServerCheckIn"
        static let all = [lastActive, current, longest, unlocked, recoverable, recoveryDeadline, monthKey, monthDays,
                          freezes, lastFreezeGrantAt, vacationUntil, lastServerCheckIn]
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    /// Counts today (Android: StreakManager.initialize). Safe to call on every foreground.
    func checkIn(at now: Date = .now) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let todayKey = Self.key(today)
        var current = defaults.integer(forKey: Key.current)
        var longest = defaults.integer(forKey: Key.longest)
        var usedFreezes = 0

        if let lastKey = defaults.string(forKey: Key.lastActive), let last = Self.date(lastKey) {
            let gap = calendar.dateComponents([.day], from: last, to: today).day ?? 0
            guard gap >= 0 else { return } // A clock change must not move the last kept day backwards.
            if gap == 1 {
                current += 1
                longest = max(longest, current)
            } else if gap > 1 {
                let missed = gap - 1
                let covered = vacationCovered(from: last, to: today)
                let uncovered = max(missed - covered, 0)
                let banked = defaults.integer(forKey: Key.freezes)
                let spend = uncovered >= 1 && uncovered <= banked ? uncovered : 0
                if uncovered == 0 || spend > 0 {
                    current += 1
                    longest = max(longest, current)
                    usedFreezes = spend
                    if spend > 0 { defaults.set(banked - spend, forKey: Key.freezes) }
                } else {
                    let lost = current
                    current = 1
                    // The new run earns its own freezes from day 7 (Android: StreakManager).
                    defaults.removeObject(forKey: Key.lastFreezeGrantAt)
                    if lost >= Self.minRecoverable {
                        defaults.set(lost, forKey: Key.recoverable)
                        defaults.set(todayKey, forKey: Key.recoveryDeadline)
                    }
                }
            }
            // gap == 0: already counted today.
        } else {
            current = 1
            if longest == 0 { longest = 1 }
        }
        current = max(current, 1)
        longest = max(longest, current)
        defaults.set(todayKey, forKey: Key.lastActive)
        defaults.set(current, forKey: Key.current)
        defaults.set(longest, forKey: Key.longest)

        if defaults.string(forKey: Key.recoveryDeadline) != todayKey {
            defaults.removeObject(forKey: Key.recoveryDeadline)
            defaults.removeObject(forKey: Key.recoverable)
        }
        recordMonth(today)
        grantFreezeIfEarned(current)
        if let until = defaults.string(forKey: Key.vacationUntil).flatMap({ Self.date($0) }), until < today {
            defaults.removeObject(forKey: Key.vacationUntil)
        }
        freezesJustUsed = usedFreezes
        load()
        reportCheckIn(todayKey)
    }

    /// Hold the streak through [days] of absence, starting today. Free, as on Android.
    @discardableResult
    func startVacation(days: Int) -> Date? {
        guard (1 ... Self.maxVacationDays).contains(days),
              let until = Calendar.current.date(byAdding: .day, value: days - 1, to: Calendar.current.startOfDay(for: .now))
        else { return nil }
        defaults.set(Self.key(until), forKey: Key.vacationUntil)
        load()
        return until
    }

    func endVacation() {
        defaults.removeObject(forKey: Key.vacationUntil)
        load()
    }

    /// The milestones up to a little past the current run (Android: milestonesFor).
    static func milestones(for current: Int) -> [StreakMilestone] {
        var list = [
            StreakMilestone(day: 3, title: "First spark", questions: 1),
            StreakMilestone(day: 7, title: "One full week", questions: 3),
            StreakMilestone(day: 14, title: "Two weeks strong", questions: 5),
            StreakMilestone(day: 30, title: "A whole month", questions: 0, perk: "A free compatibility report"),
        ]
        var next = 50
        let limit = max(current + 20, 50)
        while next <= limit {
            let title = switch next {
            case 50: "Fifty days"
            case 75: "Seventy-five days"
            case 100: "One hundred days"
            case 365: "A full year"
            default: "Still going"
            }
            let questions = switch next {
            case 50: 15
            case 75: 25
            case 100: 35
            case 365: 100
            default: next % 100 == 0 ? 35 : 8
            }
            list.append(StreakMilestone(day: next, title: title, questions: questions))
            next += next < 100 ? 25 : 50
        }
        return list
    }

    /// Claims a reached milestone from the server, which checks its own count of days. The box
    /// reopens if the server refuses or cannot be reached.
    @discardableResult func claim(_ milestone: StreakMilestone) async -> Bool {
        guard AuthService.shared.isSignedIn, current >= milestone.day, !unlocked.contains(milestone.day) else { return false }
        let epoch = generation
        let owner = AuthService.shared.accountKey
        setUnlocked(unlocked.union([milestone.day]))
        let response = await BackendClient.send("streak/claim", method: "POST", json: ["day": milestone.day, "currentStreak": current], expectedAccount: owner)
        guard epoch == generation, owner == AuthService.shared.accountKey else { return false }
        let json = response.flatMap { try? JSONSerialization.jsonObject(with: $0.data) as? [String: Any] }
        if let response, (200 ..< 300).contains(response.status), json?["granted"] as? Bool == true,
           json?["day"] as? Int == milestone.day {
            // Each reward pays once per account; a repeat claim says so rather than announcing it.
            claimNotice = json?["alreadyClaimed"] as? Bool == true
                ? "Already opened on this account. Each reward opens once."
                : "Opened: \(milestone.rewardLabel)"
            guard !Task.isCancelled else { return false }
            await AccountState.shared.refresh()
            return epoch == generation && owner == AuthService.shared.accountKey && !Task.isCancelled
        }
        if response?.status == 403, json?["code"] as? String == "milestone_not_reached" {
            claimNotice = "Almost. This one opens once day \(milestone.day) is on record. Keep your streak going."
        } else {
            claimNotice = "Couldn't reach Orbitara. Check your connection and tap again."
        }
        setUnlocked(unlocked.subtracting([milestone.day]))
        return false
    }

    /// The server confirms payment before changing the run. Retries are idempotent per day.
    func recover() async {
        guard !restoring, recoverable > 0,
              defaults.string(forKey: Key.recoveryDeadline) == Self.key(.now) else { return }
        guard AuthService.shared.isSignedIn else { claimNotice = "Sign in to restore your streak."; return }
        restoring = true
        let epoch = generation
        let owner = AuthService.shared.accountKey
        let days = recoverable
        defer { if epoch == generation { restoring = false } }
        let response = await BackendClient.send("streak/restore", method: "POST", json: ["streakDays": days])
        guard epoch == generation, owner == AuthService.shared.accountKey else { return }
        let json = response.flatMap { try? JSONSerialization.jsonObject(with: $0.data) as? [String: Any] }
        if let account = json?["account"] as? [String: Any] { AccountState.shared.apply(account) }
        guard let response, (200 ..< 300).contains(response.status), json?["restored"] as? Bool == true else {
            claimNotice = response?.status == 402 ? "You need four questions to restore this streak." : "Couldn’t restore your streak. Please try again."
            return
        }
        defaults.set(days, forKey: Key.current)
        defaults.set(max(longest, days), forKey: Key.longest)
        defaults.removeObject(forKey: Key.recoverable)
        defaults.removeObject(forKey: Key.recoveryDeadline)
        load()
        claimNotice = "Your streak is restored."
    }

    /// A streak restored from the cloud backup: the run and claimed milestones, never a payout.
    func restore(streak: Int, milestones: [Int]) {
        guard streak > current else {
            setUnlocked(unlocked.union(milestones))
            return
        }
        if defaults.string(forKey: Key.lastActive) == nil { defaults.set(Self.key(.now), forKey: Key.lastActive) }
        defaults.set(min(streak, 3650), forKey: Key.current)
        defaults.set(max(defaults.integer(forKey: Key.longest), min(streak, 3650)), forKey: Key.longest)
        setUnlocked(unlocked.union(milestones))
        load()
    }

    /// Signing out: the next account starts its own run.
    func clear() {
        generation = UUID()
        checkInPending = false
        restoring = false
        Key.all.forEach(defaults.removeObject)
        freezesJustUsed = 0
        claimNotice = nil
        load()
    }

    // MARK: Private

    private func load() {
        current = max(defaults.integer(forKey: Key.current), 1)
        longest = max(defaults.integer(forKey: Key.longest), current)
        unlocked = Set(defaults.array(forKey: Key.unlocked) as? [Int] ?? [])
        recoverable = defaults.integer(forKey: Key.recoverable)
        monthDays = Set(defaults.array(forKey: Key.monthDays) as? [Int] ?? [])
        freezes = defaults.integer(forKey: Key.freezes)
        vacationUntil = defaults.string(forKey: Key.vacationUntil).flatMap { Self.date($0) }
    }

    private func setUnlocked(_ days: Set<Int>) {
        defaults.set(Array(days).sorted(), forKey: Key.unlocked)
        unlocked = days
    }

    /// Missed days strictly between the last kept day and today that fall inside a vacation hold.
    private func vacationCovered(from last: Date, to today: Date) -> Int {
        guard let until = defaults.string(forKey: Key.vacationUntil).flatMap({ Self.date($0) }) else { return 0 }
        var covered = 0
        var day = Calendar.current.date(byAdding: .day, value: 1, to: last) ?? today
        while day < today {
            if day <= until { covered += 1 }
            day = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? today
        }
        return covered
    }

    /// One freeze each time the run passes another seven days, at most three in hand.
    private func grantFreezeIfEarned(_ current: Int) {
        let banked = defaults.integer(forKey: Key.freezes)
        guard banked < Self.maxFreezes else { return }
        let lastGrantAt = defaults.integer(forKey: Key.lastFreezeGrantAt)
        guard current / Self.freezeEarnedEvery > lastGrantAt / Self.freezeEarnedEvery else { return }
        defaults.set(min(banked + 1, Self.maxFreezes), forKey: Key.freezes)
        defaults.set(current, forKey: Key.lastFreezeGrantAt)
    }

    /// The days of this calendar month the app was opened, for the month grid.
    private func recordMonth(_ today: Date) {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: today)
        let monthKey = "\(c.year ?? 0)-\(c.month ?? 0)"
        var days = defaults.string(forKey: Key.monthKey) == monthKey ? Set(defaults.array(forKey: Key.monthDays) as? [Int] ?? []) : []
        days.insert(c.day ?? 1)
        defaults.set(monthKey, forKey: Key.monthKey)
        defaults.set(Array(days).sorted(), forKey: Key.monthDays)
    }

    /// Tells the server about today's open, once per local day, for a signed-in reader.
    private func reportCheckIn(_ todayKey: String) {
        guard AuthService.shared.isSignedIn, !checkInPending, defaults.string(forKey: Key.lastServerCheckIn) != todayKey else { return }
        let run = current
        let epoch = generation
        let owner = AuthService.shared.accountKey
        checkInPending = true
        Task {
            defer { if epoch == generation { checkInPending = false } }
            if let response = await BackendClient.send("streak/checkin", method: "POST", json: ["currentStreak": run]),
               (200 ..< 300).contains(response.status), epoch == generation, owner == AuthService.shared.accountKey {
                defaults.set(todayKey, forKey: Key.lastServerCheckIn)
            }
        }
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func key(_ date: Date) -> String { formatter.string(from: date) }
    private static func date(_ key: String) -> Date? { formatter.date(from: key).map { Calendar.current.startOfDay(for: $0) } }
}
