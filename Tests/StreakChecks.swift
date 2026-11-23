import Foundation

// Network dependencies are intentionally offline; these checks exercise the production store.
final class AuthService {
    static let shared = AuthService()
    var isSignedIn = false
    var accountKey = "local"
}
enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static var reply: Response?
    static var onSend: (() -> Void)?
    static var claims = 0
    static var restores = 0
    static var lookups = 0
    static var beforeRestoreSend: (() -> Void)?
    static func send(_ path: String, method: String, json: [String: Any], expectedAccount: String? = nil,
                     shouldSend: () -> Bool = { true }) async -> Response? {
        if path == "streak/claim" {
            precondition(expectedAccount == AuthService.shared.accountKey)
            claims += 1
            let action = onSend; onSend = nil; action?()
            await Task.yield()
            return reply
        }
        if path == "streak/restore" {
            precondition(expectedAccount == AuthService.shared.accountKey)
            let before = beforeRestoreSend; beforeRestoreSend = nil; before?()
            guard shouldSend() else { return nil }
            precondition(json["expectedDay"] as? String == "2026-01-04")
            restores += 1
            let action = onSend; onSend = nil; action?()
            return reply
        }
        if path == "streak/restore-status" {
            precondition(expectedAccount == AuthService.shared.accountKey)
            precondition(json["expectedDay"] as? String == "2026-01-04")
            lookups += 1
            let action = onSend; onSend = nil; action?()
            return reply
        }
        return nil
    }
}
final class AccountState {
    static let shared = AccountState()
    func refresh() async {}
    func apply(_ json: [String: Any]) {}
}

@main
@MainActor
enum StreakChecks {
    static func main() async {
        let suite = "orbitara.streak.checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = QuestionCheckoutStorage(directory: root)
        func day(_ value: Int) -> Date {
            Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: value, hour: 12))!
        }
        func seed(_ count: Int, freezes: Int = 0, vacation: String? = nil) -> StreakStore {
            defaults.removePersistentDomain(forName: suite)
            try! storage.remove(owner: AuthService.shared.accountKey)
            defaults.set("2026-01-01", forKey: "orbitara.streak.lastActive")
            defaults.set(count, forKey: "orbitara.streak.current")
            defaults.set(count, forKey: "orbitara.streak.longest")
            defaults.set(freezes, forKey: "orbitara.streak.freezes")
            defaults.set(vacation, forKey: "orbitara.streak.vacationUntil")
            return StreakStore(defaults: defaults, restoreStorage: storage)
        }
        let first = StreakStore(defaults: defaults, restoreStorage: storage)
        first.checkIn(at: day(1)); first.checkIn(at: day(1))
        precondition(first.current == 1 && first.monthDays == [1], "A day must count once")
        first.checkIn(at: day(2))
        precondition(first.current == 2 && first.longest == 2)
        first.checkIn(at: day(1)); first.checkIn(at: day(2))
        precondition(first.current == 2, "A backwards clock must not award another day")

        let frozen = seed(4, freezes: 1)
        frozen.checkIn(at: day(3))
        precondition(frozen.current == 5 && frozen.freezes == 0 && frozen.freezesJustUsed == 1)
        frozen.checkIn(at: day(3))
        precondition(frozen.freezesJustUsed == 0)

        let lost = seed(4, freezes: 1)
        lost.checkIn(at: day(4))
        precondition(lost.current == 1 && lost.longest == 4 && lost.recoverable == 4 && lost.freezes == 1)
        lost.checkIn(at: day(5))
        precondition(lost.recoverable == 0, "Recovery expires after the reset day")

        let held = seed(4, vacation: "2026-01-03")
        held.checkIn(at: day(4))
        precondition(held.current == 5 && held.freezes == 0)

        let earned = seed(6)
        earned.checkIn(at: day(2)); earned.checkIn(at: day(2))
        precondition(earned.current == 7 && earned.freezes == 1, "A tier only grants one freeze")
        earned.clear()
        precondition(earned.current == 1 && earned.unlocked.isEmpty && earned.monthDays.isEmpty && earned.freezes == 0)
        AuthService.shared.isSignedIn = true; AuthService.shared.accountKey = "reader-A"
        let milestone = StreakStore.milestones(for: 7).first { $0.day == 7 }!
        func response(_ status: Int, _ body: [String: Any]) -> BackendClient.Response {
            .init(status: status, data: try! JSONSerialization.data(withJSONObject: body))
        }
        let confirmed = seed(7)
        BackendClient.reply = response(200, ["granted": true, "day": 7])
        BackendClient.onSend = {
            precondition(!confirmed.unlocked.contains(7))
            precondition(!StreakStore(defaults: defaults, restoreStorage: storage).unlocked.contains(7), "An interrupted claim must stay retryable")
        }
        let accepted = await confirmed.claim(milestone)
        precondition(accepted && confirmed.unlocked.contains(7))
        let count = BackendClient.claims
        let duplicate = await confirmed.claim(milestone)
        precondition(!duplicate && BackendClient.claims == count)
        for reply in [response(200, [:]), response(200, ["granted": 1, "day": 7]), response(200, ["granted": false, "day": 7]), response(200, ["granted": true, "day": 14]), response(403, ["code": "milestone_not_reached"]), nil] {
            let rejected = seed(7); BackendClient.reply = reply
            let opened = await rejected.claim(milestone)
            precondition(!opened && !rejected.unlocked.contains(7), "Only the matching server grant can produce a review opportunity")
        }
        let switched = seed(7)
        BackendClient.reply = response(200, ["granted": true, "day": 7])
        BackendClient.onSend = { AuthService.shared.accountKey = "reader-B"; switched.clear() }
        let late = await switched.claim(milestone)
        precondition(!late && switched.unlocked.isEmpty)

        let anniversary = StreakStore.milestones(for: 345)
        precondition(anniversary.suffix(2).map(\.day) == [350, 365] && anniversary.last?.questions == 100)

        var zone = TimeZone(identifier: "America/New_York")!
        func local(_ month: Int, _ date: Int) -> Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            return calendar.date(from: DateComponents(year: 2026, month: month, day: date, hour: 12))!
        }
        defaults.removePersistentDomain(forName: suite)
        AuthService.shared.isSignedIn = false
        let travel = StreakStore(defaults: defaults, restoreStorage: storage, timeZone: { zone })
        travel.checkIn(at: local(3, 7)); travel.checkIn(at: local(3, 8)); travel.checkIn(at: local(3, 9))
        precondition(travel.current == 3 && travel.monthDays == [7, 8, 9])
        zone = TimeZone(identifier: "Pacific/Kiritimati")!
        travel.checkIn(at: local(3, 9)); travel.checkIn(at: local(3, 10))
        precondition(travel.current == 4 && travel.monthDays == [7, 8, 9, 10])
        AuthService.shared.accountKey = "reader-C"
        precondition(StreakStore(defaults: defaults, restoreStorage: storage).current == 1, "Another account cannot inherit the local streak")

        var now = day(4)
        func recoverableStore() -> StreakStore {
            now = day(4)
            _ = seed(12)
            let store = StreakStore(defaults: defaults, restoreStorage: storage, now: { now })
            store.checkIn()
            return store
        }
        AuthService.shared.isSignedIn = true
        let stale = recoverableStore()
        let staleOffer = stale.recoveryOffer()!
        BackendClient.beforeRestoreSend = { now = day(5) }
        await stale.recover(staleOffer)
        precondition(BackendClient.restores == 0 && stale.current == 2 && stale.recoverable == 0 && stale.needsRestoreCheck)
        BackendClient.reply = response(200, ["status": "expired"])
        await stale.checkRestore()
        precondition(!stale.needsRestoreCheck && BackendClient.restores == 0)

        let receipt = recoverableStore()
        let offer = receipt.recoveryOffer()!
        BackendClient.reply = response(200, ["restored": true, "streakDays": 9])
        await receipt.recover(offer)
        precondition(receipt.current == 1 && receipt.recoveryOffer() == nil && receipt.needsRestoreCheck)
        BackendClient.reply = response(200, ["status": "waiting"])
        await receipt.checkRestore()
        precondition(receipt.mayRetryRestore)
        BackendClient.reply = response(200, ["restored": true, "streakDays": 12, "restorationDay": "2026-01-04"])
        BackendClient.onSend = { now = day(5); receipt.checkIn(); precondition(receipt.current == 1) }
        await receipt.retryRestore()
        precondition(receipt.current == 13 && receipt.recoveryOffer() == nil, "A confirmed late receipt precedes the next day’s check-in")

        let other = recoverableStore()
        let oldOffer = other.recoveryOffer()!
        AuthService.shared.accountKey = "reader-D"
        other.identityChanged(to: "reader-D")
        await other.recover(oldOffer)
        precondition(other.current == 1 && BackendClient.restores == 2)

        let interrupted = recoverableStore()
        let originalOffer = interrupted.recoveryOffer()!
        BackendClient.onSend = { precondition(try! storage.read(owner: AuthService.shared.accountKey) != nil) }
        BackendClient.reply = nil
        await interrupted.recover(originalOffer)
        precondition(interrupted.needsRestoreCheck && BackendClient.restores == 3)
        now = day(5)
        let restarted = StreakStore(defaults: defaults, restoreStorage: storage, now: { now })
        restarted.checkIn()
        precondition(restarted.current == 2 && restarted.needsRestoreCheck)
        BackendClient.reply = response(200, ["status": "confirmed", "streakDays": 12, "restorationDay": "2026-01-04"])
        await restarted.checkRestore()
        precondition(restarted.current == 13 && !restarted.needsRestoreCheck && BackendClient.restores == 3)
        let recovered = StreakStore(defaults: defaults, restoreStorage: storage, now: { now })
        precondition(recovered.current == 13 && !recovered.needsRestoreCheck, "A replay must not add days again")

        let interruptedAgain = recoverableStore()
        BackendClient.reply = nil
        await interruptedAgain.recover(interruptedAgain.recoveryOffer()!)
        now = day(8)
        interruptedAgain.checkIn()
        BackendClient.reply = response(200, ["status": "confirmed", "streakDays": 12, "restorationDay": "2026-01-04"])
        await interruptedAgain.checkRestore()
        precondition(interruptedAgain.current == 1 && interruptedAgain.longest == 12)
        print("Streak checks passed: date and account guards, expired and late receipts, restart recovery without a new charge, idempotent application and later breaks.")
    }
}
