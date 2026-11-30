import Foundation
import CoreFoundation
import Observation

/// What the server says this account has (Android: BackendApiClient.applyAccountState): Pro or
/// not, and how many questions are left. The server owns these numbers; the app only shows them.
/// Updated from GET /account-state and from the `account` block every /ask reply carries.
@MainActor @Observable
final class AccountState {
    static let shared = AccountState()

    /// Pro, by the server's account state or by the App Store, whichever says so first.
    var isPremium: Bool { (AuthService.shared.isSignedIn && owner == AuthService.shared.accountKey && serverPremium) || PurchaseService.shared.isPro }
    private var storedServerPremium = false
    var serverPremium: Bool { isCurrent && AuthService.shared.isSignedIn && storedServerPremium }
    private var storedNatalChartUnlocked = false
    var natalChartUnlocked: Bool { isCurrent && AuthService.shared.isSignedIn && storedNatalChartUnlocked }
    private var storedForecast2027Unlocked = false
    var forecast2027Unlocked: Bool { isCurrent && AuthService.shared.isSignedIn && storedForecast2027Unlocked }
    /// Today's Pro questions plus any bought or earned ones; nil until the server has answered.
    private var storedQuestionsAvailable: Int?
    var questionsAvailable: Int? { isCurrent ? storedQuestionsAvailable : nil }
    private var storedWalletQuestions: Int?
    var walletQuestions: Int? { isCurrent ? storedWalletQuestions : nil }
    private var storedDailyQuestionsCap: Int?
    var dailyQuestionsCap: Int? { isCurrent ? storedDailyQuestionsCap : nil }
    private var storedDailyQuestionsRemaining: Int?
    private var dailyBalanceDate: Date?
    var dailyQuestionsRemaining: Int? { dailyQuestionsRemaining(on: .now) }
    func dailyQuestionsRemaining(on date: Date) -> Int? {
        isCurrent && dailyBalanceDate == Calendar.current.startOfDay(for: date) ? storedDailyQuestionsRemaining : nil
    }
    private var storedCompatibilityReportsAvailable: Int?
    var compatibilityReportsAvailable: Int? { isCurrent ? storedCompatibilityReportsAvailable : nil }
    private var storedCompatibilityReportsGranted: Int?
    var compatibilityReportsGranted: Int? { isCurrent ? storedCompatibilityReportsGranted : nil }
    private var storedReferralBonusesPaid: Int?
    var referralBonusesPaid: Int? { isCurrent ? storedReferralBonusesPaid : nil }

    private var owner = ""
    private var isCurrent: Bool { owner == AuthService.shared.accountKey }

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
        await reconcilePurchases() != nil
    }

    func reconcilePurchases(questionPurchase: [String: Any]? = nil) async -> [String: Any]? {
        let lease = ProfileStore.shared.lease
        var body: [String: Any] = [:]
        if let questionPurchase { body["questionPurchase"] = questionPurchase }
        guard AuthService.shared.isSignedIn,
              let response = await BackendClient.send("sync-purchases", method: "POST", json: body, expectedAccount: lease.owner),
              response.status == 200,
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              ProfileStore.shared.isCurrent(lease) else { return nil }
        apply(json)
        return json
    }

    func apply(_ json: [String: Any]) {
        owner = AuthService.shared.accountKey
        storedServerPremium = json["isPremium"] as? Bool ?? false
        storedNatalChartUnlocked = json["natalChartUnlocked"] as? Bool ?? false
        storedForecast2027Unlocked = json["forecast2027Unlocked"] as? Bool ?? false
        let questions = count(json["questions"]) ?? count(json["credits"])
        storedWalletQuestions = questions
        storedQuestionsAvailable = count(json["questionsAvailable"]) ?? questions
        storedDailyQuestionsCap = count(json["dailyQuestionsCap"])
        storedDailyQuestionsRemaining = count(json["dailyQuestionsRemaining"])
        dailyBalanceDate = Calendar.current.startOfDay(for: .now)
        if let cap = storedDailyQuestionsCap, let remaining = storedDailyQuestionsRemaining, remaining > cap {
            storedDailyQuestionsRemaining = nil
        }
        storedCompatibilityReportsAvailable = max(0, (json["compatibilityReportsRemaining"] as? Int ?? 0)
            - (json["compatibilityUsed"] as? Int ?? 0))
        storedCompatibilityReportsGranted = max(0, json["compatibilityReportsRemaining"] as? Int ?? 0)
        storedReferralBonusesPaid = max(0, json["referralBonusesPaid"] as? Int ?? 0)
    }

    private func count(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              let value = Int(exactly: number.doubleValue) else { return nil }
        return max(0, value)
    }

    /// Forgets the numbers when another account signs in, so nobody sees someone else's.
    func reset(for account: String) {
        guard owner != account else { return }
        owner = account
        storedServerPremium = false
        storedNatalChartUnlocked = false
        storedForecast2027Unlocked = false
        storedQuestionsAvailable = nil
        storedWalletQuestions = nil
        storedDailyQuestionsCap = nil
        storedDailyQuestionsRemaining = nil
        dailyBalanceDate = nil
        storedCompatibilityReportsAvailable = nil
        storedCompatibilityReportsGranted = nil
        storedReferralBonusesPaid = nil
    }
}
