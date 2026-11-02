import Foundation

/// Immutable wire operations are committed with the local page, then acknowledged by exact ID.
nonisolated struct JournalMutation: Codable, Equatable, Sendable {
    var revisionID = UUID().uuidString.lowercased()
    let entryID: String
    let payload: String
    var deleted = false
    var migration = false
}

nonisolated struct JournalCheckpoint: Codable, Equatable, Comparable, Sendable {
    let seconds: Int64
    let nanoseconds: Int32
    var isValid: Bool { (0 ... 253_402_300_799).contains(seconds) && (0 ... 999_999_999).contains(nanoseconds) }
    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.seconds == rhs.seconds ? lhs.nanoseconds < rhs.nanoseconds : lhs.seconds < rhs.seconds
    }
}

nonisolated struct JournalSyncState: Codable, Equatable, Sendable {
    var pending: [JournalMutation] = []
    var migrated = false
    var acknowledgements: [String: String] = [:]
    var checkpoint: JournalCheckpoint?
}

nonisolated struct JournalCloudCursor: Equatable, Hashable, Sendable {
    let seconds: Int64
    let nanoseconds: Int32
    let documentID: String
    var checkpoint: JournalCheckpoint { JournalCheckpoint(seconds: seconds, nanoseconds: nanoseconds) }
}
nonisolated struct JournalCloudHead: Equatable, Sendable {
    let key: String
    let entryID: String
    let revisionID: String
    let deleted: Bool
    let chunkCount: Int
    let payloadHash: String
    let updatedAt: JournalCheckpoint
}
nonisolated struct JournalCloudPage: Sendable {
    let heads: [JournalCloudHead]
    let next: JournalCloudCursor?
}

/// SDK transaction callbacks can check this without hopping to the main actor.
nonisolated final class JournalSyncLease: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true
    var isActive: Bool { lock.lock(); defer { lock.unlock() }; return active }
    func invalidate() { lock.lock(); defer { lock.unlock() }; active = false }
}

@MainActor protocol JournalCloudClient {
    func legacy(owner: String, lease: JournalSyncLease) async throws -> String?
    func upload(_ operation: JournalMutation, owner: String, lease: JournalSyncLease) async throws -> String
    func page(owner: String, since: JournalCheckpoint?, after: JournalCloudCursor?, lease: JournalSyncLease) async throws -> JournalCloudPage
    func payload(_ head: JournalCloudHead, owner: String, lease: JournalSyncLease) async throws -> String
}
