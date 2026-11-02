import Foundation

/// Logout may fail while removing Firebase's Keychain session. Keep local data until that
/// succeeds, and never apply an old reader's logout to a different current account.
@MainActor enum AccountSignOutFlow {
    enum Outcome: Equatable { case success, accountChanged }

    static func run(expectedAccount: String, currentAccount: () -> String?,
                    signOut: () throws -> Void, clearLocal: (String) -> Void) throws -> Outcome {
        guard !expectedAccount.isEmpty, currentAccount() == expectedAccount else { return .accountChanged }
        try signOut()
        guard currentAccount() == nil else { return .accountChanged }
        clearLocal(expectedAccount)
        return .success
    }
}
