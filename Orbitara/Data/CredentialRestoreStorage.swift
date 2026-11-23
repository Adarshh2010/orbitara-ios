import Foundation
import Security

/// Injected so host checks never open the reader's real Keychain.
@MainActor struct CredentialKeychainClient {
    let read: ([String: Any]) -> (OSStatus, Data?)
    let update: ([String: Any], [String: Any]) -> OSStatus
    let add: ([String: Any]) -> OSStatus
}

/// Kept in this device's Keychain alongside Firebase's cached credential, including across
/// app removal. Contains UID hashes and state only; no tokens, email or profile fields.
@MainActor struct CredentialRestoreStorage: CredentialRestorePersistence {
    let client: CredentialKeychainClient
    private var query: [String: Any] { [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.orbitara.astrology.credential-restore",
        kSecAttrAccount as String: "restore-guard-v1",
        kSecAttrSynchronizable as String: false,
        kSecUseDataProtectionKeychain as String: true
    ] }

    func read() throws -> Data? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, data) = client.read(request)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw failure(status) }
        guard let data else { throw failure(errSecDecode) }
        return data
    }

    func write(_ data: Data) throws {
        let attributes = [kSecValueData as String: data]
        var status = client.update(query, attributes)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = client.add(item)
            if status == errSecDuplicateItem { status = client.update(query, attributes) }
        }
        guard status == errSecSuccess else { throw failure(status) }
    }

    private func failure(_ status: OSStatus) -> NSError { NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
}
