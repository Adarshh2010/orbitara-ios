import Foundation
import Security
import UIKit

extension CredentialRestoreGuard {
    static let shared = CredentialRestoreGuard(storage: CredentialRestoreStorage(client: CredentialKeychainClient(
        read: { query in
            // A locked/prewarmed launch must not mistake temporarily inaccessible metadata
            // for an absent barrier (some iOS versions report item-not-found while locked).
            guard UIApplication.shared.isProtectedDataAvailable else { return (errSecInteractionNotAllowed, nil) }
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, result as? Data)
        },
        update: { SecItemUpdate($0 as CFDictionary, $1 as CFDictionary) },
        add: { SecItemAdd($0 as CFDictionary, nil) }
    )))
}
