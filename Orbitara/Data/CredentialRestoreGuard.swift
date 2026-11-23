import CryptoKit
import Foundation
import Observation

@MainActor protocol CredentialRestorePersistence {
    func read() throws -> Data?
    func write(_ data: Data) throws
}

/// Blocks cached restoration after a requested/confirmed erasure. Only a successful fresh
/// credential exchange may admit that identity again; token refresh is not fresh sign-in.
@MainActor @Observable final class CredentialRestoreGuard {
    nonisolated enum Reason: String, Codable, Sendable { case pendingDeletion, deleted, unreadable }
    private struct Record: Codable { let schema: Int; let entries: [String: Reason] }
    private var entries: [String: Reason] = [:]
    private(set) var unreadable = false
    private var observed: ProfileIdentity?
    private var admitted: ProfileIdentity?
    private let storage: any CredentialRestorePersistence

    init(storage: any CredentialRestorePersistence) { self.storage = storage; reload() }

    func observe(_ sdkIdentity: ProfileIdentity?) {
        if sdkIdentity != observed { admitted = nil; observed = sdkIdentity }
    }

    func reason(for identity: ProfileIdentity) -> Reason? {
        if admitted == identity { return nil }
        return unreadable ? .unreadable : entries[Self.digest(identity.key)]
    }

    /// Persistence is required before any destructive remote request. A failed attempt remains
    /// usable in this process, while its ambiguous outcome cannot auto-restore after restart.
    func beginDeletion(_ identity: ProfileIdentity) throws {
        guard !identity.key.isEmpty, !identity.isGuest, !unreadable else { throw CocoaError(.fileReadCorruptFile) }
        var next = entries; next[Self.digest(identity.key)] = .pendingDeletion
        try persist(next)
        entries = next; observed = identity; admitted = identity
    }

    func confirmDeletion(_ identity: ProfileIdentity) {
        var next = entries; next[Self.digest(identity.key)] = .deleted
        if admitted?.key == identity.key { admitted = nil }
        entries = next
        // Even a failed confirmation write leaves the already-durable pending barrier intact.
        try? persist(next)
    }

    func freshAuthentication(_ identity: ProfileIdentity) {
        guard !identity.key.isEmpty, !identity.isGuest else { return }
        if unreadable { reload() }
        if !unreadable {
            var next = entries; next.removeValue(forKey: Self.digest(identity.key))
            if (try? persist(next)) != nil { entries = next }
        }
        // If storage is temporarily unavailable, this explicit sign-in is usable now. The
        // unchanged on-disk barrier will conservatively require sign-in again after restart.
        observed = identity; admitted = identity
    }

    func reload() {
        do {
            guard let bytes = try storage.read() else { entries = [:]; unreadable = false; return }
            guard bytes.count <= 1_048_576 else { throw CocoaError(.fileReadCorruptFile) }
            let record = try JSONDecoder().decode(Record.self, from: bytes)
            guard record.schema == 1, record.entries.allSatisfy({ key, value in
                key.count == 64 && key.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } && value != .unreadable
            }) else { throw CocoaError(.fileReadCorruptFile) }
            entries = record.entries; unreadable = false
        } catch { unreadable = true }
    }

    private func persist(_ value: [String: Reason]) throws {
        let bytes = try JSONEncoder().encode(Record(schema: 1, entries: value))
        guard bytes.count <= 1_048_576 else { throw CocoaError(.fileWriteOutOfSpace) }
        try storage.write(bytes)
    }

    nonisolated private static func digest(_ uid: String) -> String {
        SHA256.hash(data: Data(uid.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
