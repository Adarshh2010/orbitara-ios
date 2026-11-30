import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader-A", isSignedIn = true, emailVerified = true
    var email: String? = "owner@example.invalid"
}
@MainActor final class PurchaseService { static let shared = PurchaseService(); var isPro = false }
@MainActor final class ProfileStore {
    struct Lease { let owner: String }
    static let shared = ProfileStore()
    var lease: Lease { Lease(owner: AuthService.shared.accountKey) }
    func isCurrent(_ expected: Lease) -> Bool { expected.owner == lease.owner }
}
@MainActor final class StreakStore { static let shared = StreakStore(); var current = 4, longest = 8 }
@MainActor enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static func send(_ path: String, method: String = "GET", json: [String: Any]? = nil, expectedAccount: String? = nil) async -> Response? {
        preconditionFailure("Unexpected network call")
    }
}

@main enum AdminPreviewChecks {
    @MainActor static func main() {
        let hash = "0869740dabe947d0a05f6d42d959a217239fc9e5c1073c6ffb5006e00bff4b36"
        precondition(AdminAccess.hash(email: "  OWNER@EXAMPLE.INVALID\n") == hash)
        precondition(AdminAccess.permits(debug: true, signedIn: false, verified: false, email: nil, hashes: ""))
        precondition(AdminAccess.permits(debug: false, signedIn: true, verified: true, email: "Owner@Example.Invalid", hashes: "bad, \(hash.uppercased()) "))
        for (signedIn, verified, email, hashes) in [
            (false, true, "owner@example.invalid", hash), (true, false, "owner@example.invalid", hash),
            (true, true, "someone@example.invalid", hash), (true, true, "owner@example.invalid", ""),
            (true, true, "owner@example.invalid", "$(ADMIN_EMAIL_HASHES)"), (true, true, "", hash)
        ] {
            precondition(!AdminAccess.permits(debug: false, signedIn: signedIn, verified: verified, email: email, hashes: hashes))
        }
        let live = AccountState()
        live.reset(for: "reader-A")
        live.apply(["isPremium": false, "natalChartUnlocked": false, "forecast2027Unlocked": false,
            "questions": 7, "questionsAvailable": 10, "dailyQuestionsCap": 10, "dailyQuestionsRemaining": 3, "compatibilityReportsRemaining": 2, "compatibilityUsed": 1])
        var allowed = true
        let previews = AdminPreviewStore(account: { AuthService.shared.accountKey }, allowed: { allowed })
        let display = AccountPresentation(live: live, previews: previews)
        precondition(!display.isPremium && display.walletQuestions == 7 && display.questionsAvailable == 10)
        precondition(display.dailyQuestionsCap == 10 && display.dailyQuestionsRemaining == 3)
        precondition(previews.set(AdminPreview(pro: true, natal: true, forecast: true, reports: 5, questions: 100, streak: 30)))
        precondition(display.isPremium && display.natalChartUnlocked && display.forecast2027Unlocked && display.compatibilityReportsAvailable == 5 && display.questionsAvailable == 100)
        precondition(display.dailyQuestionsCap == nil && display.dailyQuestionsRemaining == nil,
                     "Preview cannot mix live daily allowances into its synthetic balance")
        precondition(!live.isPremium && !live.natalChartUnlocked && !live.forecast2027Unlocked && live.walletQuestions == 7 && live.compatibilityReportsAvailable == 1,
                     "Presentation preview changed verified account state")
        live.apply(["isPremium": false, "questions": 12, "questionsAvailable": 14, "compatibilityReportsRemaining": 3])
        precondition(display.questionsAvailable == 100 && live.questionsAvailable == 14, "Live refresh destroyed preview or received fake balance")
        previews.reset()
        precondition(!display.isPremium && display.questionsAvailable == 14 && display.compatibilityReportsAvailable == 3)
        precondition(previews.set(AdminPreview(pro: true, questions: -100, streak: Int.max)))
        precondition(previews.value?.questions == 0 && previews.value?.streak == 3650)
        allowed = false
        precondition(!previews.isActive && !display.isPremium)
        precondition(!previews.set(AdminPreview(pro: true)), "Denied administrator could enable preview")
        allowed = true
        precondition(!previews.isActive, "Rejected write retained an earlier preview")
        precondition(previews.set(AdminPreview(pro: true, natal: true, reports: 9, questions: 999)))
        AuthService.shared.accountKey = "reader-B"
        precondition(!previews.isActive && !display.isPremium && !display.natalChartUnlocked && display.walletQuestions == nil,
                     "Old preview or live grants leaked to a new account before reset")
        previews.reset() // AuthService applies this synchronously on every identity transition.
        AuthService.shared.accountKey = "reader-A"
        precondition(!previews.isActive && !display.isPremium && display.walletQuestions == 12)
        let fresh = AdminPreviewStore(account: { AuthService.shared.accountKey }, allowed: { true })
        precondition(!fresh.isActive, "Preview unexpectedly persisted outside its session")
        print("Admin preview checks passed: hashed/verified release access, debug access, denied/unconfigured gates, presentation-only grants, live refresh, bounded inputs, permission changes, account isolation and reset. No real account, purchase, network, clipboard or preference write was used.")
    }
}
