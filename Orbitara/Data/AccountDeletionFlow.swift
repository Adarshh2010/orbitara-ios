import Foundation

enum AccountErasureReceipt { case dataErased, accountErased }

/// Keeps the requested identity fixed across Firebase's asynchronous auth listener updates.
/// The gateways are injected so lifecycle races can be checked without deleting a real account.
@MainActor final class AccountDeletionFlow {
    enum Outcome { case success, inProgress, accountChanged, cloudUnavailable }
    private var isRunning = false

    func run(uid: String, currentAccount: () -> String?,
             eraseCloud: (String) async -> AccountErasureReceipt?,
             revokeApple: () async throws -> Void,
             deleteIdentity: () async throws -> Void,
             eraseLocal: (String) -> Void,
             endSession: (String) -> Void) async throws -> Outcome {
        guard !isRunning else { return .inProgress }
        guard !uid.isEmpty, currentAccount() == uid else { return .accountChanged }
        isRunning = true
        defer { isRunning = false }
        // Apple's token must be revoked while the Firebase identity still exists.
        try await revokeApple()
        guard currentAccount() == uid else { return .accountChanged }
        guard let receipt = await eraseCloud(uid) else { return .cloudUnavailable }
        if receipt == .dataErased {
            // Compatibility with a backend that leaves Firebase deletion to the client.
            guard currentAccount() == uid else { return .accountChanged }
            try await deleteIdentity()
        }
        // A successful delete may already have delivered the signed-out listener callback.
        // Even if another reader signed in meanwhile, erase only the original reader's files.
        eraseLocal(uid)
        if currentAccount() == nil || currentAccount() == uid { endSession(uid) }
        return .success
    }
}
