import Foundation

enum ReferralResponse {
    static func parse(status: Int, data: Data) -> ReferralClaimResult {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .retry }
        let account = (json["account"] as? [String: Any]).flatMap { value -> Data? in
            guard value["questionsAvailable"] is Int || value["questions"] is Int || value["credits"] is Int else { return nil }
            return try? JSONSerialization.data(withJSONObject: value)
        }
        if (200..<300).contains(status), json["success"] as? Bool == true, let account,
           let reward = json["rewardQuestions"] as? Int, (0...100).contains(reward) {
            return .applied(account: account, reward: reward)
        }
        switch status {
        case 409 where json["code"] as? String == "not_new_account": return .rejected("Invites are for new accounts, within their first 30 days.")
        case 409:
            guard let account else { return .retry }; return .alreadyApplied(account: account)
        case 400: return .rejected("This invite couldn't be applied. Check that it is a friend's code and try again.")
        case 404: return .rejected("That invite code wasn't found. Check the code and try again.")
        default: return .retry
        }
    }
}
