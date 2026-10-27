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
    static func send(_ path: String, method: String, json: [String: Any], expectedAccount: String? = nil) async -> Response? {
        if path == "streak/claim" {
            precondition(expectedAccount == AuthService.shared.accountKey)
            claims += 1
            let action = onSend; onSend = nil; action?()
            await Task.yield()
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
enum StreakChecks {
    static func main() async {
        let suite = "orbitara.streak.checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func day(_ value: Int) -> Date {
            Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: value, hour: 12))!
        }
        func seed(_ count: Int, freezes: Int = 0, vacation: String? = nil) -> StreakStore {
            defaults.removePersistentDomain(forName: suite)
            defaults.set("2026-01-01", forKey: "orbitara.streak.lastActive")
            defaults.set(count, forKey: "orbitara.streak.current")
            defaults.set(count, forKey: "orbitara.streak.longest")
            defaults.set(freezes, forKey: "orbitara.streak.freezes")
            defaults.set(vacation, forKey: "orbitara.streak.vacationUntil")
            return StreakStore(defaults: defaults)
        }
        let first = StreakStore(defaults: defaults)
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
        let accepted = await confirmed.claim(milestone)
        precondition(accepted && confirmed.unlocked.contains(7))
        let count = BackendClient.claims
        let duplicate = await confirmed.claim(milestone)
        precondition(!duplicate && BackendClient.claims == count)
        for reply in [response(200, [:]), response(200, ["granted": false, "day": 7]), response(200, ["granted": true, "day": 14]), response(403, ["code": "milestone_not_reached"]), nil] {
            let rejected = seed(7); BackendClient.reply = reply
            let opened = await rejected.claim(milestone)
            precondition(!opened && !rejected.unlocked.contains(7), "Only the matching server grant can produce a review opportunity")
        }
        let switched = seed(7)
        BackendClient.reply = response(200, ["granted": true, "day": 7])
        BackendClient.onSend = { AuthService.shared.accountKey = "reader-B"; switched.clear() }
        let late = await switched.claim(milestone)
        precondition(!late && switched.unlocked.isEmpty)
        print("Streak checks passed: days, freezes, gaps, recovery/vacation, original-account claim receipts, malformed/denied grants, duplicate claims and sign-out races.")
    }
}
