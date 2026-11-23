import Foundation
import Security

@MainActor private final class MemoryStorage: CredentialRestorePersistence {
    var bytes: Data?
    var readFails = false
    var writeFails = false
    var writes = 0
    func read() throws -> Data? {
        if readFails { throw CocoaError(.fileReadNoPermission) }
        return bytes
    }
    func write(_ data: Data) throws {
        writes += 1
        if writeFails { throw CocoaError(.fileWriteOutOfSpace) }
        bytes = data
    }
}

/// Exercises the production Keychain adapter using injected operations only.
@MainActor private final class MemoryKeychain {
    var bytes: Data?
    var readStatus: OSStatus?
    var updateStatus: OSStatus?
    var addStatus: OSStatus?
    var updates = 0
    var adds = 0
    private func check(_ query: [String: Any]) {
        precondition(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        precondition(query[kSecAttrService as String] as? String == "com.orbitara.astrology.credential-restore")
        precondition(query[kSecAttrAccount as String] as? String == "restore-guard-v1")
        precondition(query[kSecAttrSynchronizable as String] as? Bool == false)
        precondition(query[kSecUseDataProtectionKeychain as String] as? Bool == true)
    }
    var storage: CredentialRestoreStorage {
        CredentialRestoreStorage(client: CredentialKeychainClient(read: { [self] query in
            check(query)
            precondition(query[kSecReturnData as String] as? Bool == true)
            precondition(query[kSecMatchLimit as String] as? String == kSecMatchLimitOne as String)
            return (readStatus ?? (bytes == nil ? errSecItemNotFound : errSecSuccess), bytes)
        }, update: { [self] query, attributes in
            check(query); updates += 1
            if let updateStatus { return updateStatus }
            guard bytes != nil else { return errSecItemNotFound }
            bytes = attributes[kSecValueData as String] as? Data
            return errSecSuccess
        }, add: { [self] query in
            check(query); adds += 1
            precondition(query[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
            if let addStatus { return addStatus }
            bytes = query[kSecValueData as String] as? Data
            return errSecSuccess
        }))
    }
}

@main enum CredentialRestoreChecks {
    @MainActor static func main() throws {
        let a = ProfileIdentity(key: "fixture-deleted-A", isGuest: false)
        let b = ProfileIdentity(key: "fixture-kept-B", isGuest: false)
        let memory = MemoryStorage()
        let active = CredentialRestoreGuard(storage: memory)
        active.observe(a)
        precondition(active.reason(for: a) == nil)
        try active.beginDeletion(a)
        precondition(active.reason(for: a) == nil, "An unsuccessful deletion can be retried in the same session")
        let pending = memory.bytes!
        let json = String(decoding: pending, as: UTF8.self)
        precondition(!json.contains(a.key) && json.contains("pendingDeletion"))
        let restarted = CredentialRestoreGuard(storage: memory)
        restarted.observe(a)
        precondition(restarted.reason(for: a) == .pendingDeletion && restarted.reason(for: b) == nil)
        // SDK listeners and refreshes cannot count as fresh sign-in, including A/B/A switches.
        restarted.observe(a); restarted.observe(b); restarted.observe(a)
        precondition(restarted.reason(for: a) == .pendingDeletion)
        active.confirmDeletion(a)
        precondition(active.reason(for: a) == .deleted)
        precondition(CredentialRestoreGuard(storage: memory).reason(for: a) == .deleted)

        try active.beginDeletion(b); active.confirmDeletion(b)
        active.freshAuthentication(a)
        let afterFresh = CredentialRestoreGuard(storage: memory)
        precondition(afterFresh.reason(for: a) == nil && afterFresh.reason(for: b) == .deleted)

        // Confirmation failure retains the already-persisted pending barrier after relaunch.
        let diskFull = MemoryStorage(), failed = CredentialRestoreGuard(storage: diskFull)
        diskFull.writeFails = true
        expectFailure { try failed.beginDeletion(a) }
        precondition(diskFull.bytes == nil && failed.reason(for: a) == nil)
        diskFull.writeFails = false
        try failed.beginDeletion(a)
        diskFull.writeFails = true
        failed.confirmDeletion(a)
        precondition(failed.reason(for: a) == .deleted)
        precondition(CredentialRestoreGuard(storage: diskFull).reason(for: a) == .pendingDeletion)
        failed.freshAuthentication(a)
        precondition(failed.reason(for: a) == nil)
        precondition(CredentialRestoreGuard(storage: diskFull).reason(for: a) == .pendingDeletion)
        failed.observe(b); failed.observe(a)
        precondition(failed.reason(for: a) == .deleted, "A process-only admission ends when the SDK identity changes")

        // Invalid and newer metadata is preserved. Fresh credentials may admit one process,
        // but no damaged bytes are replaced by an empty record.
        let invalid = [Data("broken".utf8), Data(repeating: 0, count: 1_048_577),
            Data(#"{"schema":2,"entries":{}}"#.utf8),
            Data(#"{"schema":1,"entries":{"invalid":"deleted"}}"#.utf8),
            Data(("{\"schema\":1,\"entries\":{\"" + String(repeating: "a", count: 64) + "\":\"unreadable\"}}").utf8)]
        for bytes in invalid {
            let broken = MemoryStorage(); broken.bytes = bytes
            let guarded = CredentialRestoreGuard(storage: broken)
            precondition(guarded.reason(for: a) == .unreadable && guarded.reason(for: b) == .unreadable)
            expectFailure { try guarded.beginDeletion(a) }
            guarded.freshAuthentication(a)
            precondition(guarded.reason(for: a) == nil && guarded.reason(for: b) == .unreadable)
            precondition(broken.bytes == bytes && broken.writes == 0)
            precondition(CredentialRestoreGuard(storage: broken).reason(for: a) == .unreadable)
        }
        let locked = MemoryStorage(); locked.readFails = true
        let lockedGuard = CredentialRestoreGuard(storage: locked)
        precondition(lockedGuard.reason(for: a) == .unreadable)
        locked.readFails = false; lockedGuard.reload()
        precondition(lockedGuard.reason(for: a) == nil)
        expectFailure { try lockedGuard.beginDeletion(.local) }

        let keychain = MemoryKeychain(), storage = keychain.storage
        let missing = try storage.read()
        precondition(missing == nil)
        try storage.write(pending)
        precondition(keychain.updates == 1 && keychain.adds == 1)
        let firstLaunch = CredentialRestoreGuard(storage: storage)
        precondition(firstLaunch.reason(for: a) == .pendingDeletion)
        firstLaunch.confirmDeletion(a)
        precondition(keychain.updates == 2 && keychain.adds == 1)
        // No app-container preferences/files are necessary to recover the barrier.
        precondition(CredentialRestoreGuard(storage: keychain.storage).reason(for: a) == .deleted)
        keychain.readStatus = errSecInteractionNotAllowed
        expectFailure { _ = try storage.read() }
        precondition(CredentialRestoreGuard(storage: storage).reason(for: a) == .unreadable)
        keychain.readStatus = errSecSuccess; keychain.bytes = nil
        expectFailure { _ = try storage.read() }
        keychain.readStatus = nil
        keychain.updateStatus = errSecAuthFailed
        let additions = keychain.adds
        expectFailure { try storage.write(pending) }
        precondition(keychain.adds == additions, "Update errors cannot fall back to creating a different item")
        keychain.updateStatus = nil; keychain.addStatus = errSecInteractionNotAllowed
        expectFailure { try storage.write(pending) }
        keychain.addStatus = errSecDuplicateItem
        let attempts = keychain.updates
        expectFailure { try storage.write(pending) }
        precondition(keychain.updates == attempts + 2, "A duplicate add retries the same update exactly once")
        print("Credential restoration: persistent erasure barriers, fresh-sign-in admission, corruption/lock/failure handling and injected Keychain checks passed")
    }

    @MainActor private static func expectFailure(_ operation: () throws -> Void) {
        do { try operation(); preconditionFailure("Expected the operation to fail") } catch { }
    }
}
