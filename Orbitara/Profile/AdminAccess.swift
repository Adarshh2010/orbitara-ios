import CryptoKit
import Foundation

/// This gates local QA screens, never backend permissions or real purchase entitlements.
@MainActor enum AdminAccess {
    static var allowed: Bool {
        #if DEBUG
        let debug = true
        #else
        let debug = false
        #endif
        return permits(debug: debug, signedIn: AuthService.shared.isSignedIn,
            verified: AuthService.shared.emailVerified, email: AuthService.shared.email,
            hashes: Bundle.main.object(forInfoDictionaryKey: "OrbitaraAdminEmailHashes") as? String ?? "")
    }
    static func permits(debug: Bool, signedIn: Bool, verified: Bool, email: String?, hashes: String) -> Bool {
        if debug { return true }
        guard signedIn, verified, let email else { return false }
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        let digest = hash(email: normalized)
        return hashes.split(separator: ",").contains { raw in
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return value.count == 64 && value == digest
        }
    }
    static func hash(email: String) -> String {
        SHA256.hash(data: Data(("orbitara-admin:" + email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()).utf8))
            .map { String(format: "%02x", $0) }.joined()
    }
}
