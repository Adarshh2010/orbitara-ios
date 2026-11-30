import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader-A", isSignedIn = true
}
@MainActor final class PurchaseService {
    static let shared = PurchaseService()
    var isPro = false
}
@MainActor final class ProfileStore {
    struct Lease { let owner: String }
    static let shared = ProfileStore()
    var lease: Lease { Lease(owner: AuthService.shared.accountKey) }
    func isCurrent(_ expected: Lease) -> Bool { expected.owner == lease.owner }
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
            "questions": 10, "questionsAvailable": 12, "dailyQuestionsCap": 10, "dailyQuestionsRemaining": 2, "compatibilityReportsRemaining": 4])
        precondition(state.isPremium)
        precondition(state.dailyQuestionsCap == 10 && state.dailyQuestionsRemaining == 2 && state.walletQuestions == 10 && state.questionsAvailable == 12)
        AuthService.shared.accountKey = "reader-B"
        precondition(!state.isPremium, "A new account cannot inherit server Pro while reset/refresh is pending")
        precondition(!state.natalChartUnlocked && !state.forecast2027Unlocked && state.walletQuestions == nil && state.questionsAvailable == nil && state.compatibilityReportsAvailable == nil,
                     "A new account cannot inherit other server grants while reset/refresh is pending")
        precondition(state.dailyQuestionsCap == nil && state.dailyQuestionsRemaining == nil)
        state.reset(for: "reader-B"); state.apply(["isPremium": false])
        precondition(!state.isPremium)
        precondition(state.walletQuestions == nil && state.questionsAvailable == nil && state.dailyQuestionsRemaining == nil,
                     "An absent balance or allowance must not be invented as zero")
        state.apply(["isPremium": true, "credits": 1, "dailyQuestionsCap": 10, "dailyQuestionsRemaining": NSNull()])
        precondition(state.walletQuestions == 1 && state.questionsAvailable == 1 && state.dailyQuestionsRemaining == nil)
        state.apply(["isPremium": true, "questions": 4, "questionsAvailable": 4, "dailyQuestionsCap": 10, "dailyQuestionsRemaining": 0])
        precondition(state.dailyQuestionsRemaining == 0 && state.questionsAvailable == 4 && state.walletQuestions == 4,
                     "Spent Pro allowance must remain distinct from usable bought/earned questions")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        precondition(state.dailyQuestionsRemaining(on: tomorrow) == nil && state.walletQuestions == 4,
                     "Yesterday’s Pro allowance must not carry over with the wallet")
        state.apply(["questions": true, "questionsAvailable": "5", "dailyQuestionsCap": 10, "dailyQuestionsRemaining": 11])
        precondition(state.walletQuestions == nil && state.questionsAvailable == nil && state.dailyQuestionsRemaining == nil)
        state.apply(["questions": 1.5, "dailyQuestionsRemaining": true])
        precondition(state.walletQuestions == nil && state.dailyQuestionsRemaining == nil)
        state.apply(["questions": -5, "dailyQuestionsCap": 0, "dailyQuestionsRemaining": 0])
        precondition(state.walletQuestions == 0 && state.dailyQuestionsRemaining == 0)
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
