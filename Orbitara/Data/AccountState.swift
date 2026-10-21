import Foundation
import Observation

/// What the server says this account has (Android: BackendApiClient.applyAccountState): Pro or
/// not, and how many questions are left. The server owns these numbers; the app only shows them.
/// Updated from GET /account-state and from the `account` block every /ask reply carries.
@Observable
final class AccountState {
    static let shared = AccountState()

    /// Pro, by the server's account state or by the App Store, whichever says so first.
    var isPremium: Bool { serverPremium || PurchaseService.shared.isPro }
    private(set) var serverPremium = false
    private(set) var natalChartUnlocked = false
    /// Today's Pro questions plus any bought or earned ones; nil until the server has answered.
    private(set) var questionsAvailable: Int?

    @ObservationIgnored private var owner = ""

    func refresh() async {
        let account = AuthService.shared.accountKey
        guard AuthService.shared.isSignedIn,
              let response = await BackendClient.send("account-state"),
              response.status == 200,
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              account == AuthService.shared.accountKey
        else { return }
        apply(json)
    }

    func apply(_ json: [String: Any]) {
        owner = AuthService.shared.accountKey
        serverPremium = json["isPremium"] as? Bool ?? false
        natalChartUnlocked = json["natalChartUnlocked"] as? Bool ?? false
        let questions = max(0, (json["questions"] as? Int) ?? (json["credits"] as? Int) ?? 0)
        questionsAvailable = max(0, (json["questionsAvailable"] as? Int) ?? questions)
    }

    /// Forgets the numbers when another account signs in, so nobody sees someone else's.
    func reset(for account: String) {
        guard owner != account else { return }
        owner = account
        serverPremium = false
        natalChartUnlocked = false
        questionsAvailable = nil
    }
}
