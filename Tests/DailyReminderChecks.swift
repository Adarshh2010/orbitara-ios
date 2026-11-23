import Foundation
import UserNotifications

@MainActor final class AuthService { static let shared = AuthService(); var accountKey = "reader-A" }
@MainActor final class ProfileStore { static let shared = ProfileStore(); var profile: UserProfile? }
@MainActor final class BudgetFiles: DailyLoopOwnedPersistence {
    var bytes: Data?
    func read(owner: String) throws -> Data? { bytes }
    func write(_ data: Data, owner: String) throws { bytes = data }
    func remove(owner: String) throws { bytes = nil }
}
@MainActor enum DailyLoopRuntime {
    private static let epoch = UUID()
    static let files = BudgetFiles()
    static var clock = Date(timeIntervalSince1970: 1_800_000_000)
    static var available = true
    static var deliveryLedger = makeLedger()
    static func makeLedger() -> DailyLoopDeliveryLedger {
        DailyLoopDeliveryLedger(storage: files, available: { available }, clock: { clock })
    }
    static var session: ProfileSessionLease? {
        .init(owner: AuthService.shared.accountKey, epoch: epoch)
    }
    static var settings = DailyLoopSettings()
    static var record: DailyLoopSettingsStore.Record? {
        .init(owner: AuthService.shared.accountKey, settings: settings, revision: epoch)
    }
    static func requests(expected record: DailyLoopSettingsStore.Record, now: Date, ticket: UUID,
                         reserved: [String: Date]) async -> [DailyLoopQueuedRequest] {
        let fire = now.addingTimeInterval(3600)
        let limit = DailyLoopDeliveryLimit(calendar: .current, cap: record.settings.frequency.cap)
        guard limit.allows(fire, occupied: reserved.values) else { return [] }
        let request = UNNotificationRequest(identifier: DailyLoopReceipt.prefix + ticket.uuidString,
            content: UNMutableNotificationContent(), trigger: nil)
        return [DailyLoopQueuedRequest(request: request, fire: fire, limit: limit, observed: [:])]
    }
}
enum DailyLoopReceipt { static let prefix = "orbitara.contextual." }
@MainActor final class DailyReadingSelectionStore { static let shared = DailyReadingSelectionStore(); var saved: String? }
@MainActor enum DailyReadingChoiceBridge {
    static func sign(profile: UserProfile) async -> String? { preconditionFailure("System selection adapter must not run in host checks") }
}
enum SunSign { static func name(month: Int, day: Int) -> String { "Sign-\(month)-\(day)" } }
struct FakeReading { let headline: String }
enum DailyHoroscopeService {
    static func cached(sign: String, date: String) -> FakeReading? { FakeReading(headline: "Reading for \(sign)") }
    static func dateKey(_ date: Date) -> String { String(Int(date.timeIntervalSince1970 / 86400)) }
}
enum TodayText { static func sentenceCase(_ text: String) -> String { text } }
enum JournalPrompts { static func forDate(_ date: Date) -> String { "A reflection" } }

@MainActor private final class ReminderHarness: DailyReminderClient {
    var selectionID = "SUN"
    var pauseNextSign = false
    var signContinuation: CheckedContinuation<String?, Never>?
    func readingSign(profile: UserProfile) async -> String? {
        if pauseNextSign {
            pauseNextSign = false
            return await withCheckedContinuation { signContinuation = $0 }
        }
        return selectionID == "SUN" ? SunSign.name(month: profile.birthMonth, day: profile.birthDay) : "Selected-\(selectionID)"
    }
    var allowed = true
    var requests: [String: UNNotificationRequest] = [:]
    var pauseNextAdd = false, pauseNextPending = false
    var addContinuation: CheckedContinuation<Void, Never>?
    var pendingContinuation: CheckedContinuation<[String], Never>?
    var removals: [[String]] = []
    var adds = 0
    func authorized() async -> Bool { allowed }
    func pendingIdentifiers() async -> [String] {
        if pauseNextPending {
            pauseNextPending = false
            return await withCheckedContinuation { pendingContinuation = $0 }
        }
        return Array(requests.keys)
    }
    func remove(_ ids: [String]) { removals.append(ids); for id in ids { requests.removeValue(forKey: id) } }
    func removeAll() { requests = [:] }
    func add(_ request: UNNotificationRequest) async {
        adds += 1
        if pauseNextAdd {
            pauseNextAdd = false
            await withCheckedContinuation { addContinuation = $0 }
        }
        requests[request.identifier] = request
    }
    func wait(_ condition: () -> Bool) async {
        for _ in 0..<1000 { if condition() { return }; await Task.yield() }
        preconditionFailure("Expected scheduling operation did not start")
    }
}

@main enum DailyReminderChecks {
    @MainActor static func main() async {
        let h = ReminderHarness()
        let suite = "orbitara.reminders.fixture.\(UUID())"
        // Use the persistent domain associated with this specific test suite only.
        let testStorage = UserDefaults(suiteName: suite)!
        defer { testStorage.removePersistentDomain(forName: suite) }
        DailyReminders.client = h; DailyReminders.defaults = testStorage
        for slot in DailyReminders.slots { DailyReminders.set(slot, on: true) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var a = UserProfile(); a.name = "Reader A"; a.birthDay = 18; a.birthMonth = 6; a.birthYear = "1998"
        var b = a; b.name = "Reader B"; b.birthMonth = 12
        ProfileStore.shared.profile = a
        await DailyReminders.reschedule(profile: a, now: now)
        precondition(!h.requests.isEmpty && h.requests.count <= 14)
        precondition(h.requests.keys.allSatisfy { !$0.contains("reader-A") })
        precondition(h.requests.keys.contains { $0.hasPrefix("orbitara.daily.night.") })
        let initial = Set(h.requests.keys)
        await DailyReminders.reschedule(profile: a, now: now)
        precondition(Set(h.requests.keys).isDisjoint(with: initial), "A new plan needs distinct IDs so stale cleanup cannot remove it")

        DailyReminders.cancelAll(); h.pauseNextAdd = true
        let lateAdd = Task { await DailyReminders.reschedule(profile: a, now: now) }
        await h.wait { h.addContinuation != nil }
        DailyReminders.cancelAll()
        AuthService.shared.accountKey = "reader-B"; ProfileStore.shared.profile = b
        await DailyReminders.reschedule(profile: b, now: now)
        let bPlan = Set(h.requests.keys)
        precondition(!bPlan.isEmpty)
        h.addContinuation!.resume(); h.addContinuation = nil
        await lateAdd.value
        precondition(Set(h.requests.keys) == bPlan, "A late A request must be removed without touching B's plan")
        precondition(h.requests.values.filter { $0.identifier.hasPrefix("orbitara.daily.morning.") }.allSatisfy { $0.content.title == "Sign-12-18 · today" })

        DailyReminders.cancelAll()
        AuthService.shared.accountKey = "reader-A"; ProfileStore.shared.profile = a
        h.pauseNextPending = true
        let lateRead = Task { await DailyReminders.reschedule(profile: a, now: now) }
        await h.wait { h.pendingContinuation != nil }
        DailyReminders.cancelAll()
        AuthService.shared.accountKey = "reader-B"; ProfileStore.shared.profile = b
        await DailyReminders.reschedule(profile: b, now: now)
        let nextBPlan = Set(h.requests.keys)
        h.pendingContinuation!.resume(returning: Array(nextBPlan)); h.pendingContinuation = nil
        await lateRead.value
        precondition(Set(h.requests.keys) == nextBPlan, "A stale pending-list callback must not clear B's notifications")
        let count = h.adds
        await DailyReminders.reschedule(profile: a, now: now)
        precondition(h.adds == count && Set(h.requests.keys) == nextBPlan, "An old view must not schedule its profile into the current account")
        h.allowed = false
        await DailyReminders.reschedule(profile: b, now: now)
        precondition(h.requests.isEmpty && h.adds == count)
        h.allowed = true; h.pauseNextAdd = true
        let cancelled = Task { await DailyReminders.reschedule(profile: b, now: now) }
        await h.wait { h.addContinuation != nil }
        cancelled.cancel(); h.addContinuation!.resume(); h.addContinuation = nil
        await cancelled.value
        precondition(h.requests.isEmpty)
        // A reading-basis switch during chart lookup must not publish its stale plan.
        h.selectionID = "MOON"; h.pauseNextSign = true
        let lateSign = Task { await DailyReminders.reschedule(profile: b, now: now) }
        await h.wait { h.signContinuation != nil }
        h.selectionID = "RISING"
        await DailyReminders.reschedule(profile: b, now: now)
        let risingPlan = Set(h.requests.keys)
        h.signContinuation!.resume(returning: "Selected-MOON"); h.signContinuation = nil
        await lateSign.value
        precondition(!risingPlan.isEmpty && Set(h.requests.keys) == risingPlan)
        let morning = h.requests.values.filter { $0.identifier.hasPrefix("orbitara.daily.morning.") }
        precondition(!morning.isEmpty && morning.allSatisfy { $0.content.title == "Selected-RISING · today" && $0.content.body == "Reading for Selected-RISING" })
        DailyReminders.cancelAll()
        h.pauseNextSign = true
        let loggedOutSign = Task { await DailyReminders.reschedule(profile: b, now: now) }
        await h.wait { h.signContinuation != nil }
        DailyReminders.cancelAll(); AuthService.shared.accountKey = "reader-C"
        h.signContinuation!.resume(returning: "Selected-RISING"); h.signContinuation = nil
        await loggedOutSign.value
        precondition(h.requests.isEmpty)
        ProfileStore.shared.profile = nil
        await DailyReminders.reschedule(profile: b, now: now)
        precondition(h.requests.isEmpty && h.pendingContinuation == nil && h.addContinuation == nil)
        ProfileStore.shared.profile = b
        await DailyReminders.reschedule(profile: b, now: now)
        let fixedPlan = Set(h.requests.keys)
        precondition(!fixedPlan.isEmpty)
        DailyLoopRuntime.settings.mode = .contextual
        await DailyReminders.reschedule(profile: b, now: now)
        precondition(h.requests.count == 1 && h.requests.keys.allSatisfy { $0.hasPrefix(DailyLoopReceipt.prefix) })
        DailyLoopRuntime.settings.mode = .reminders
        await DailyReminders.reschedule(profile: b, now: now)
        precondition(!h.requests.isEmpty && h.requests.keys.allSatisfy { $0.hasPrefix("orbitara.daily.") })
        h.pauseNextAdd = true
        let staleFixed = Task { await DailyReminders.reschedule(profile: b, now: now) }
        await h.wait { h.addContinuation != nil }
        DailyLoopRuntime.settings.mode = .off
        await DailyReminders.reschedule(profile: b, now: now)
        h.addContinuation!.resume(); h.addContinuation = nil
        await staleFixed.value
        precondition(h.requests.isEmpty, "Off must remove the fixed plan and discard a late add")
        DailyLoopRuntime.files.bytes = nil
        DailyLoopRuntime.settings.mode = .contextual
        DailyLoopRuntime.settings.frequency = .minimal
        await DailyReminders.reschedule(profile: b, now: now)
        let dismissed = h.requests.keys.first!
        let fire = DailyLoopRuntime.deliveryLedger.reservations()![DailyLoopDeliveryLedger.fingerprint(dismissed)]!
        h.requests.removeAll()
        DailyLoopRuntime.clock = fire.addingTimeInterval(1)
        DailyLoopRuntime.deliveryLedger = DailyLoopRuntime.makeLedger()
        await DailyReminders.reschedule(profile: b, now: DailyLoopRuntime.clock)
        precondition(h.requests.isEmpty, "A delivered-and-dismissed request still occupies its slot after restart")

        let ledger = DailyLoopRuntime.deliveryLedger
        let later = DailyLoopRuntime.clock.addingTimeInterval(3600)
        let pendingKey = DailyLoopDeliveryLedger.fingerprint("pending")
        precondition(ledger.reserve(id: "pending", fire: later))
        let oldSnapshot = ledger.awaitingCancellation()
        ledger.cancel(["pending"], except: [])
        ledger.confirmCancellations(oldSnapshot, pending: [])
        precondition(ledger.reservations()?[pendingKey] == later, "A list started before cancellation cannot confirm it")
        let requested = ledger.awaitingCancellation()
        ledger.confirmCancellations(requested, pending: ["pending"])
        precondition(ledger.reservations()?[pendingKey] == later)
        ledger.confirmCancellations(requested, pending: [])
        precondition(ledger.reservations()?[pendingKey] == nil)

        precondition(ledger.reserve(id: "near", fire: DailyLoopRuntime.clock.addingTimeInterval(60)))
        ledger.cancel(["near"], except: [])
        ledger.confirmCancellations(ledger.awaitingCancellation(), pending: [])
        precondition(ledger.reservations()?[DailyLoopDeliveryLedger.fingerprint("near")] != nil, "A near-trigger cancellation remains reserved")
        DailyLoopRuntime.files.bytes = nil
        let pushedAt = DailyLoopRuntime.clock
        let plannedTime = pushedAt.addingTimeInterval(3 * 3600)
        let one = DailyLoopDeliveryLimit(calendar: .current, cap: 1)
        precondition(one.allows(plannedTime, occupied: []))
        precondition(ledger.observe(["campaign.fixture": pushedAt]))
        precondition(!ledger.observe(["campaign.fixture": pushedAt]))
        precondition(!ledger.reserve(id: "planned", fire: plannedTime, limit: one), "A push observed after planning uses the slot")
        precondition(ledger.reserve(id: "tomorrow", fire: plannedTime.addingTimeInterval(86400), limit: one))
        precondition(ledger.reserve(id: "adding", fire: later))
        ledger.cancelAll(except: ["adding"])
        ledger.confirmCancellations(ledger.awaitingCancellation(), pending: [])
        precondition(ledger.reservations()?[DailyLoopDeliveryLedger.fingerprint("adding")] == later)
        DailyLoopRuntime.available = false
        precondition(ledger.reservations() == nil && !ledger.reserve(id: "locked", fire: later))
        let previousAdds = h.adds
        await DailyReminders.reschedule(profile: b, now: DailyLoopRuntime.clock)
        precondition(h.adds == previousAdds, "An unavailable budget must prevent personalized requests")
        DailyLoopRuntime.available = true
        DailyLoopRuntime.files.bytes = Data("unknown".utf8)
        precondition(ledger.reservations() == nil && !ledger.reserve(id: "corrupt", fire: later))
        print("Daily reminder checks passed: reading basis, mode changes, account and callback races, permission gates, dismissed delivery after restart, cancellation confirmation, in-flight adds, campaign budget and unavailable storage. Delivery was faked.")
    }
}
