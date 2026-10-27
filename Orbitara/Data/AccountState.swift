import Foundation
import Observation

/// What the server says this account has (Android: BackendApiClient.applyAccountState): Pro or
/// not, and how many questions are left. The server owns these numbers; the app only shows them.
/// Updated from GET /account-state and from the `account` block every /ask reply carries.
@MainActor @Observable
final class AccountState {
    static let shared = AccountState()

    /// Pro, by the server's account state or by the App Store, whichever says so first.
    var isPremium: Bool { (AuthService.shared.isSignedIn && owner == AuthService.shared.accountKey && serverPremium) || PurchaseService.shared.isPro }
    private(set) var serverPremium = false
    private(set) var natalChartUnlocked = false
    private(set) var forecast2027Unlocked = false
    /// Today's Pro questions plus any bought or earned ones; nil until the server has answered.
    private(set) var questionsAvailable: Int?
    private(set) var walletQuestions: Int?
    private(set) var compatibilityReportsAvailable: Int?
    private(set) var compatibilityReportsGranted: Int?
    private(set) var referralBonusesPaid: Int?

    private var owner = ""

    @discardableResult
    func refresh() async -> Bool {
        let account = AuthService.shared.accountKey
        guard AuthService.shared.isSignedIn,
              let response = await BackendClient.send("account-state", expectedAccount: account),
              response.status == 200,
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              account == AuthService.shared.accountKey
        else { return false }
        apply(json)
        return true
    }

    /// Reconciles receipts on the shared backend; the client never grants its own questions.
    @discardableResult
    func syncPurchases() async -> Bool {
        let account = AuthService.shared.accountKey
        guard AuthService.shared.isSignedIn,
              let response = await BackendClient.send("sync-purchases", method: "POST", json: [:], expectedAccount: account),
              response.status == 200,
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              account == AuthService.shared.accountKey else { return false }
        apply(json)
        return true
    }

    func apply(_ json: [String: Any]) {
        owner = AuthService.shared.accountKey
        serverPremium = json["isPremium"] as? Bool ?? false
        natalChartUnlocked = json["natalChartUnlocked"] as? Bool ?? false
        forecast2027Unlocked = json["forecast2027Unlocked"] as? Bool ?? false
        let questions = max(0, (json["questions"] as? Int) ?? (json["credits"] as? Int) ?? 0)
        walletQuestions = questions
        questionsAvailable = max(0, (json["questionsAvailable"] as? Int) ?? questions)
        compatibilityReportsAvailable = max(0, (json["compatibilityReportsRemaining"] as? Int ?? 0)
            - (json["compatibilityUsed"] as? Int ?? 0))
        compatibilityReportsGranted = max(0, json["compatibilityReportsRemaining"] as? Int ?? 0)
        referralBonusesPaid = max(0, json["referralBonusesPaid"] as? Int ?? 0)
    }

    /// Forgets the numbers when another account signs in, so nobody sees someone else's.
    func reset(for account: String) {
        guard owner != account else { return }
        owner = account
        serverPremium = false
        natalChartUnlocked = false
        forecast2027Unlocked = false
        questionsAvailable = nil
        walletQuestions = nil
        compatibilityReportsAvailable = nil
        compatibilityReportsGranted = nil
        referralBonusesPaid = nil
    }
}
