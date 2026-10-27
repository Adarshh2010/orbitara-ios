import CryptoKit
import FirebaseFirestore
import Foundation
import OrbitaraCore

extension ReferralStore {
    static let shared = ReferralStore(defaults: .standard, account: { AuthService.shared.accountKey },
        signedIn: { AuthService.shared.isSignedIn }, normalize: { ReferralPolicy.shared.normalize(raw: $0) },
        register: ReferralBridge.register, claim: ReferralBridge.claim,
        applyAccount: { data in
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { AccountState.shared.apply(json) }
        })
}

enum ReferralBridge {
    static func register(uid: String) async -> String? {
        guard uid == AuthService.shared.accountKey, AuthService.shared.isSignedIn else { return nil }
        for attempt in 0..<3 {
            let hex = SHA256.hash(data: Data("\(uid)#\(attempt)".utf8)).map { String(format: "%02x", $0) }.joined()
            guard let candidate = ReferralPolicy.shared.codeFromDigest(hex: hex), !Task.isCancelled,
                  uid == AuthService.shared.accountKey, AuthService.shared.isSignedIn else { return nil }
            let database = Firestore.firestore()
            let ref = database.collection("referralCodes").document(candidate)
            do {
                let result = try await database.runTransaction { transaction, error in
                    do {
                        let snapshot = try transaction.getDocument(ref)
                        if snapshot.exists {
                            return snapshot.data()?["uid"] as? String == uid ? candidate : nil
                        }
                        transaction.setData(["uid": uid, "createdAt": FieldValue.serverTimestamp()], forDocument: ref)
                        return candidate
                    } catch let failure as NSError { error?.pointee = failure; return nil }
                }
                guard uid == AuthService.shared.accountKey, AuthService.shared.isSignedIn, !Task.isCancelled else { return nil }
                if let result = result as? String, result == candidate { return candidate }
            } catch { return nil }
        }
        return nil
    }

    static func claim(uid: String, code: String) async -> ReferralClaimResult {
        guard let response = await BackendClient.send("referral/claim", method: "POST", json: ["code": code],
            expectedAccount: uid) else { return .retry }
        return ReferralResponse.parse(status: response.status, data: response.data)
    }
}
