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
@MainActor @Observable
final class StreakStore {
    static let shared = StreakStore(restoreStorage: QuestionCheckoutStorage(directory:
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Orbitara/StreakRestores", isDirectory: true)))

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

    var isOnVacation: Bool { vacationUntil.map { calendar.startOfDay(for: now()) <= $0 } ?? false }

    struct RecoveryOffer: Equatable {
        let days: Int
        fileprivate let date: String
        fileprivate let owner: String
        fileprivate let generation: UUID
    }

    static let restoreCost = 4
    static let maxFreezes = 3
    static let maxVacationDays = 30
    private static let minRecoverable = 3
    private static let freezeEarnedEvery = 7

    private let defaults: UserDefaults
    private let restoreStorage: QuestionCheckoutStorage
    private let now: () -> Date
    private let timeZone: () -> TimeZone
    private var owner: String
    private var generation = UUID()
    private var checkInPending = false
    private var checkInDeferred = false
    private(set) var restoring = false
    private var restoreRecord: RestoreRecord?
    private var restoreStorageUnavailable = false
    private(set) var mayRetryRestore = false
    var needsRestoreCheck: Bool { restoreStorageUnavailable || (restoreRecord != nil && restoreRecord?.applied == nil) }

    private struct RestoreRecord: Codable, Equatable {
        struct Application: Codable, Equatable { let current: Int; let longest: Int }
        let owner: String
        let date: String
        let days: Int
        var applied: Application?
    }
    private var pendingClaims: Set<Int> = []
    private enum Key {
        static let owner = "orbitara.streak.owner"
        static let lastActive = "orbitara.streak.lastActive"
        static let lastBreak = "orbitara.streak.lastBreak"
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
        static let all = [lastActive, lastBreak, current, longest, unlocked, recoverable, recoveryDeadline, monthKey, monthDays,
                          freezes, lastFreezeGrantAt, vacationUntil, lastServerCheckIn]
    }

    init(defaults: UserDefaults = .standard, restoreStorage: QuestionCheckoutStorage, now: @escaping () -> Date = Date.init,
         timeZone: @escaping () -> TimeZone = { .current }) {
        self.defaults = defaults
        self.restoreStorage = restoreStorage
        self.now = now
        self.timeZone = timeZone
        owner = AuthService.shared.accountKey
        if let stored = defaults.string(forKey: Key.owner), stored != owner {
            Key.all.forEach(defaults.removeObject)
        }
        defaults.set(owner, forKey: Key.owner)
        load()
        reloadRestore()
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone()
        return calendar
    }

    /// Counts today (Android: StreakManager.initialize). Safe to call on every foreground.
    func checkIn(at instant: Date? = nil) {
        guard owner == AuthService.shared.accountKey else { return }
        if restoring { checkInDeferred = true; return }
        let calendar = self.calendar
        let today = calendar.startOfDay(for: instant ?? now())
        let todayKey = Self.key(today, calendar: calendar)
        if restoreRecord?.date != todayKey { mayRetryRestore = false }
        var current = defaults.integer(forKey: Key.current)
        var longest = defaults.integer(forKey: Key.longest)
        var usedFreezes = 0

        if let lastKey = defaults.string(forKey: Key.lastActive), let last = Self.date(lastKey, calendar: calendar) {
            let gap = calendar.dateComponents([.day], from: last, to: today).day ?? 0
            guard gap >= 0 else { return } // A clock change must not move the last kept day backwards.
            if gap == 1 {
                current += 1
                longest = max(longest, current)
            } else if gap > 1 {
                let missed = gap - 1
                let covered = vacationCovered(from: last, missed: missed, calendar: calendar)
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
                    defaults.set(todayKey, forKey: Key.lastBreak)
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
            defaults.set(todayKey, forKey: Key.lastBreak)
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
        recordMonth(today, calendar: calendar)
        grantFreezeIfEarned(current)
        if let until = defaults.string(forKey: Key.vacationUntil).flatMap({ Self.date($0, calendar: calendar) }), until < today {
            defaults.removeObject(forKey: Key.vacationUntil)
        }
        freezesJustUsed = usedFreezes
        load()
        reportCheckIn(todayKey)
    }

    /// Hold the streak through [days] of absence, starting today. Free, as on Android.
    @discardableResult
    func startVacation(days: Int) -> Date? {
        let calendar = self.calendar
        guard owner == AuthService.shared.accountKey, (1 ... Self.maxVacationDays).contains(days),
              let until = calendar.date(byAdding: .day, value: days - 1, to: calendar.startOfDay(for: now()))
        else { return nil }
        defaults.set(Self.key(until, calendar: calendar), forKey: Key.vacationUntil)
        load()
        return until
    }

    func endVacation() {
        guard owner == AuthService.shared.accountKey else { return }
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
        let limit = max(min(current, 100_000) + 20, 50)
        while next <= limit {
            let title = switch next {
            case 50: "Fifty days"
            case 75: "Seventy-five days"
            case 100: "One hundred days"
            default: "Still going"
            }
            let questions = switch next {
            case 50: 15
            case 75: 25
            case 100: 35
            default: next % 100 == 0 ? 35 : 8
            }
            list.append(StreakMilestone(day: next, title: title, questions: questions))
            next += next < 100 ? 25 : 50
        }
        if limit >= 365 { list.append(StreakMilestone(day: 365, title: "A full year", questions: 100)) }
        return list.sorted { $0.day < $1.day }
    }

    private struct ClaimReceipt: Decodable { let granted: Bool; let day: Int }
    private struct RestoreReceipt: Decodable { let restored: Bool; let streakDays: Int; let restorationDay: String? }
    private struct RestoreStatus: Decodable { let status: String; let streakDays: Int?; let restorationDay: String? }

    /// Only a matching server receipt opens the milestone. A retry after interruption is safe.
    @discardableResult func claim(_ milestone: StreakMilestone) async -> Bool {
        guard owner == AuthService.shared.accountKey, AuthService.shared.isSignedIn,
              current >= milestone.day, !unlocked.contains(milestone.day),
              pendingClaims.insert(milestone.day).inserted else { return false }
        let epoch = generation
        let owner = self.owner
        defer { if epoch == generation { pendingClaims.remove(milestone.day) } }
        let response = await BackendClient.send("streak/claim", method: "POST", json: ["day": milestone.day, "currentStreak": current], expectedAccount: owner)
        guard epoch == generation, owner == AuthService.shared.accountKey else { return false }
        let json = response.flatMap { try? JSONSerialization.jsonObject(with: $0.data) as? [String: Any] }
        if let response, (200 ..< 300).contains(response.status),
           let receipt = try? JSONDecoder().decode(ClaimReceipt.self, from: response.data),
           receipt.granted, receipt.day == milestone.day {
            setUnlocked(unlocked.union([milestone.day]))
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
        return false
    }

    func recoveryOffer() -> RecoveryOffer? {
        guard !needsRestoreCheck else { return nil }
        return availableOffer()
    }

    private func availableOffer() -> RecoveryOffer? {
        let date = Self.key(now(), calendar: calendar)
        guard owner == AuthService.shared.accountKey, (Self.minRecoverable ... 3650).contains(recoverable),
              defaults.string(forKey: Key.recoveryDeadline) == date else { return nil }
        return RecoveryOffer(days: recoverable, date: date, owner: owner, generation: generation)
    }

    /// The server confirms payment before changing the run. Retries are idempotent per day.
    func recover(_ offer: RecoveryOffer) async {
        guard !restoring, recoveryOffer() == offer else { return }
        guard AuthService.shared.isSignedIn else { claimNotice = "Sign in to restore your streak."; return }
        let record = RestoreRecord(owner: owner, date: offer.date, days: offer.days, applied: nil)
        guard saveRestore(record) else { return }
        await sendRestore(offer, record: record)
    }

    func retryRestore() async {
        guard !restoring, mayRetryRestore, let record = restoreRecord, record.applied == nil,
              let offer = availableOffer(), offer.date == record.date, offer.days == record.days,
              AuthService.shared.isSignedIn else { return }
        await sendRestore(offer, record: record)
    }

    private func sendRestore(_ offer: RecoveryOffer, record: RestoreRecord) async {
        restoring = true
        mayRetryRestore = false
        defer { finishRestoreCheck(epoch: offer.generation, date: record.date) }
        let response = await BackendClient.send("streak/restore", method: "POST",
            json: ["streakDays": offer.days, "expectedDay": offer.date], expectedAccount: offer.owner,
            shouldSend: { self.availableOffer() == offer && self.restoreRecord == record })
        guard ownsRestore(record, epoch: offer.generation) else { return }
        let json = response.flatMap { try? JSONSerialization.jsonObject(with: $0.data) as? [String: Any] }
        if response?.status == 402 {
            if let account = json?["account"] as? [String: Any] { AccountState.shared.apply(account) }
            guard removeRestore() else { return }
            claimNotice = "You need four questions to restore this streak."
            return
        }
        guard let response, (200 ..< 300).contains(response.status),
              let receipt = try? JSONDecoder().decode(RestoreReceipt.self, from: response.data),
              receipt.restored, receipt.streakDays == offer.days,
              receipt.restorationDay == nil || receipt.restorationDay == offer.date else {
            claimNotice = "Check the original restore before trying again."
            return
        }
        if let account = json?["account"] as? [String: Any] { AccountState.shared.apply(account) }
        confirmRestore(record)
    }

    /// Checks the original day without starting a new restore or spending questions.
    func checkRestore() async {
        guard !restoring, owner == AuthService.shared.accountKey, AuthService.shared.isSignedIn else { return }
        if restoreStorageUnavailable { reloadRestore() }
        guard let record = restoreRecord, record.applied == nil else { return }
        let epoch = generation
        restoring = true
        mayRetryRestore = false
        defer { finishRestoreCheck(epoch: epoch, date: record.date) }
        let response = await BackendClient.send("streak/restore-status", method: "POST",
            json: ["expectedDay": record.date], expectedAccount: record.owner)
        guard ownsRestore(record, epoch: epoch) else { return }
        guard let response, response.status == 200,
              let receipt = try? JSONDecoder().decode(RestoreStatus.self, from: response.data) else {
            let offer = availableOffer()
            mayRetryRestore = offer?.date == record.date && offer?.days == record.days
            claimNotice = "Couldn’t check your restore. Try checking again when connected."
            return
        }
        switch receipt.status {
        case "confirmed" where receipt.streakDays == record.days && receipt.restorationDay == record.date:
            confirmRestore(record)
            await AccountState.shared.refresh()
        case "expired":
            guard removeRestore() else { return }
            claimNotice = "The restore expired without a recorded charge."
        case "waiting":
            let offer = availableOffer()
            mayRetryRestore = offer?.date == record.date && offer?.days == record.days
            claimNotice = mayRetryRestore ? "You can retry the original restore today." : "No receipt yet. Check again later."
        case "confirmed", "legacy":
            claimNotice = "This receipt needs a closer look. Contact support before starting another restore."
        default:
            claimNotice = "Couldn’t confirm this restore. Check again."
        }
    }

    private func ownsRestore(_ record: RestoreRecord, epoch: UUID) -> Bool {
        generation == epoch && AuthService.shared.accountKey == record.owner && restoreRecord == record
    }

    private func finishRestoreCheck(epoch: UUID, date: String) {
        guard epoch == generation else { return }
        restoring = false
        let deferred = checkInDeferred
        checkInDeferred = false
        if deferred || Self.key(now(), calendar: calendar) != date { checkIn() }
    }

    private func confirmRestore(_ record: RestoreRecord) {
        let calendar = self.calendar
        let active = defaults.string(forKey: Key.lastActive).flatMap { Self.date($0, calendar: calendar) }
        let restoredOn = Self.date(record.date, calendar: calendar)
        let elapsed = active.flatMap { last in restoredOn.flatMap { calendar.dateComponents([.day], from: $0, to: last).day } } ?? 0
        // A cloud backup can already contain a restored run. Only add the restoration to
        // a run whose length could have accumulated locally since the recorded break.
        let continuous = restoreIsPartOfCurrentRun(record)
        let restored = continuous && current <= elapsed + 1 ? record.days + current - 1 : record.days
        var applied = record
        applied.applied = .init(current: restored, longest: max(longest, restored))
        guard saveRestore(applied) else { return }
        applyRestore(applied)
        claimNotice = "Your streak is restored."
    }

    private func restoreIsPartOfCurrentRun(_ record: RestoreRecord) -> Bool {
        let lastBreak = defaults.string(forKey: Key.lastBreak) ?? record.date
        let lastActive = defaults.string(forKey: Key.lastActive) ?? ""
        return lastBreak <= record.date && lastActive >= record.date
    }

    private func applyRestore(_ record: RestoreRecord) {
        guard let applied = record.applied else { return }
        if defaults.string(forKey: Key.lastActive) == nil {
            defaults.set(record.date, forKey: Key.lastActive)
            defaults.set(record.date, forKey: Key.lastBreak)
        }
        if restoreIsPartOfCurrentRun(record) {
            defaults.set(max(current, applied.current), forKey: Key.current)
        }
        defaults.set(max(longest, applied.longest), forKey: Key.longest)
        if defaults.string(forKey: Key.recoveryDeadline) == record.date {
            defaults.removeObject(forKey: Key.recoverable)
            defaults.removeObject(forKey: Key.recoveryDeadline)
        }
        load()
    }

    private func saveRestore(_ record: RestoreRecord) -> Bool {
        do {
            try restoreStorage.write(JSONEncoder().encode(record), owner: record.owner)
            restoreRecord = record
            return true
        } catch {
            claimNotice = "Couldn’t save the restore on this device. Please try again."
            return false
        }
    }

    private func removeRestore() -> Bool {
        do {
            try restoreStorage.remove(owner: owner)
            restoreRecord = nil
            return true
        } catch {
            claimNotice = "Couldn’t clear this restore. Please check again."
            return false
        }
    }

    private func reloadRestore() {
        restoreRecord = nil
        restoreStorageUnavailable = false
        do {
            guard let data = try restoreStorage.read(owner: owner) else { return }
            let record = try JSONDecoder().decode(RestoreRecord.self, from: data)
            guard record.owner == owner, (Self.minRecoverable ... 3650).contains(record.days),
                  Self.date(record.date, calendar: calendar) != nil else { throw CocoaError(.fileReadCorruptFile) }
            if let applied = record.applied {
                guard (record.days ... 103_650).contains(applied.current), applied.longest >= applied.current
                else { throw CocoaError(.fileReadCorruptFile) }
            }
            restoreRecord = record
            applyRestore(record)
        } catch {
            restoreStorageUnavailable = true
            claimNotice = "Couldn’t open the saved restore. Try checking again."
        }
    }

    /// A streak restored from the cloud backup: the run and claimed milestones, never a payout.
    func restore(streak: Int, milestones: [Int]) {
        guard owner == AuthService.shared.accountKey else { return }
        guard streak > current else {
            setUnlocked(unlocked.union(milestones))
            return
        }
        if defaults.string(forKey: Key.lastActive) == nil { defaults.set(Self.key(now(), calendar: calendar), forKey: Key.lastActive) }
        defaults.set(min(streak, 3650), forKey: Key.current)
        defaults.set(max(defaults.integer(forKey: Key.longest), min(streak, 3650)), forKey: Key.longest)
        if streak >= recoverable, recoverable > 0 {
            defaults.removeObject(forKey: Key.recoverable)
            defaults.removeObject(forKey: Key.recoveryDeadline)
        }
        setUnlocked(unlocked.union(milestones))
        load()
    }

    func identityChanged(to newOwner: String) {
        let changed = owner != newOwner
        invalidateRequests()
        if changed { clearValues() }
        owner = newOwner
        defaults.set(newOwner, forKey: Key.owner)
        reloadRestore()
    }

    /// Signing out: the next account starts its own run.
    func clear() {
        invalidateRequests()
        clearValues()
        owner = AuthService.shared.accountKey
        defaults.set(owner, forKey: Key.owner)
        reloadRestore()
    }

    func deleteRestore(owner uid: String) {
        try? restoreStorage.remove(owner: uid)
        if owner == uid { reloadRestore() }
    }

    private func invalidateRequests() {
        generation = UUID()
        checkInPending = false
        checkInDeferred = false
        restoring = false
        pendingClaims = []
        mayRetryRestore = false
    }

    private func clearValues() {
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
        vacationUntil = defaults.string(forKey: Key.vacationUntil).flatMap { Self.date($0, calendar: calendar) }
    }

    private func setUnlocked(_ days: Set<Int>) {
        defaults.set(Array(days).sorted(), forKey: Key.unlocked)
        unlocked = days
    }

    /// Missed days strictly between the last kept day and today that fall inside a vacation hold.
    private func vacationCovered(from last: Date, missed: Int, calendar: Calendar) -> Int {
        guard let until = defaults.string(forKey: Key.vacationUntil).flatMap({ Self.date($0, calendar: calendar) }) else { return 0 }
        let span = calendar.dateComponents([.day], from: last, to: until).day ?? 0
        return min(missed, max(0, span))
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
    private func recordMonth(_ today: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: today)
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
            guard epoch == generation, owner == AuthService.shared.accountKey else { return }
            if let response = await BackendClient.send("streak/checkin", method: "POST", json: ["currentStreak": run], expectedAccount: owner),
               (200 ..< 300).contains(response.status), epoch == generation, owner == AuthService.shared.accountKey {
                defaults.set(todayKey, forKey: Key.lastServerCheckIn)
            }
        }
    }

    private static func key(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func date(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...9999).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]),
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              Self.key(date, calendar: calendar) == key else { return nil }
        return calendar.startOfDay(for: date)
    }
}
