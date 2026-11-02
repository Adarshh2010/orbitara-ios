import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader-A", isSignedIn = true
}
@MainActor final class PurchaseService {
    static let shared = PurchaseService()
    var isPro = false
}
@MainActor enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static var response: Response?
    static var onSend: (() -> Void)?
    static func send(_ path: String, method: String = "GET", json: [String: Any]? = nil, expectedAccount: String? = nil) async -> Response? {
        precondition(expectedAccount == AuthService.shared.accountKey)
        let action = onSend; onSend = nil; action?(); await Task.yield(); return response
    }
}
@main enum AccountAccessChecks {
    @MainActor static func main() async {
        let state = AccountState.shared
        state.reset(for: "reader-A"); state.apply(["isPremium": true, "natalChartUnlocked": true, "forecast2027Unlocked": true,
            "questions": 10, "questionsAvailable": 12, "compatibilityReportsRemaining": 4])
        precondition(state.isPremium)
        AuthService.shared.accountKey = "reader-B"
        precondition(!state.isPremium, "A new account cannot inherit server Pro while reset/refresh is pending")
        precondition(!state.natalChartUnlocked && !state.forecast2027Unlocked && state.walletQuestions == nil && state.questionsAvailable == nil && state.compatibilityReportsAvailable == nil,
                     "A new account cannot inherit other server grants while reset/refresh is pending")
        state.reset(for: "reader-B"); state.apply(["isPremium": false])
        precondition(!state.isPremium)
        PurchaseService.shared.isPro = true; precondition(state.isPremium)
        PurchaseService.shared.isPro = false
        BackendClient.response = .init(status: 200, data: Data("{\"isPremium\":true}".utf8))
        BackendClient.onSend = { AuthService.shared.accountKey = "reader-C"; state.reset(for: "reader-C") }
        let refreshed = await state.refresh()
        precondition(!refreshed && !state.isPremium, "A previous account's server reply cannot unlock the new one")
        state.apply(["isPremium": true]); precondition(state.isPremium)
        AuthService.shared.isSignedIn = false
        precondition(!state.isPremium, "A non-signed-in session cannot inherit an old server grant")
        AuthService.shared.accountKey = "local"; AuthService.shared.isSignedIn = false
        precondition(!state.isPremium)
        print("Account access checks passed: immediate UID-bound server Pro, independent current-store access and late server-response rejection. No real account, store or network operation was used.")
    }
}
