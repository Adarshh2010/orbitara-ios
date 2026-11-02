import CryptoKit
import Foundation

/// Remote completions may update local state only for the same live lease/account. Logging out
/// and back in to the same UID cannot revive an earlier operation. All transport is injected.
@MainActor final class JournalSyncCoordinator {
    enum Outcome: Equatable { case success, retry, obsolete, busy }
    private let store: JournalStore
    private let client: any JournalCloudClient
    private let account: () -> String?
    private let now: () -> Date
    private var running: JournalSyncLease?

    init(store: JournalStore, client: any JournalCloudClient, account: @escaping () -> String?, now: @escaping () -> Date = Date.init) {
        self.store = store; self.client = client; self.account = account; self.now = now
    }
    func cancel() { running?.invalidate() }

    func synchronize(owner: String) async -> Outcome {
        guard running == nil else { return .busy }
        guard !owner.isEmpty, account() == owner, !Task.isCancelled else { return .obsolete }
        let lease = JournalSyncLease(), deadline = now().addingTimeInterval(480)
        running = lease
        defer { lease.invalidate(); running = nil }
        func current() -> Bool { lease.isActive && account() == owner && !Task.isCancelled }
        do {
            let state = try store.syncState(expectedAccount: owner)
            if state.checkpoint == nil {
                let legacy = try await client.legacy(owner: owner, lease: lease)
                guard current() else { return .obsolete }
                if let legacy { _ = try store.mergeLegacyForSync(legacy, expectedAccount: owner) }
            }
            try store.prepareSyncMigration(expectedAccount: owner)
            var sent = 0
            while current(), let operation = try store.syncState(expectedAccount: owner).pending.first {
                let head = try await client.upload(operation, owner: owner, lease: lease)
                guard current() else { return .obsolete }
                try store.acknowledge(operation, headRevision: head, expectedAccount: owner)
                sent += 1
                if now() >= deadline { return .retry }
                if sent % 200 == 0 { await Task.yield() }
            }
            guard current() else { return .obsolete }
            let saved = try store.syncState(expectedAccount: owner).checkpoint
            let since = saved?.isValid == true ? saved : nil
            var after: JournalCloudCursor?, visited: Set<JournalCloudCursor> = []
            var newest = since
            repeat {
                let page = try await client.page(owner: owner, since: since, after: after, lease: lease)
                guard current() else { return .obsolete }
                for head in page.heads {
                    guard head.updatedAt.isValid else { throw CocoaError(.fileReadCorruptFile) }
                    let payload = head.deleted ? "" : try await client.payload(head, owner: owner, lease: lease)
                    guard current() else { return .obsolete }
                    let hash = SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
                    guard hash == head.payloadHash else { throw CocoaError(.fileReadCorruptFile) }
                    let entry = head.deleted ? nil : try JournalStore.cloudEntry(payload, expectedID: head.entryID)
                    try store.applyCloud(id: head.entryID, revision: head.revisionID, entry: entry, expectedAccount: owner)
                    newest = max(newest ?? head.updatedAt, head.updatedAt)
                    if now() >= deadline { return .retry }
                }
                if let cursor = page.next {
                    guard !page.heads.isEmpty, visited.insert(cursor).inserted else { throw CocoaError(.fileReadCorruptFile) }
                }
                after = page.next
            } while after != nil && current()
            guard current() else { return .obsolete }
            if let newest { try store.saveCheckpoint(newest, expectedAccount: owner) }
            return .success
        } catch {
            return current() ? .retry : .obsolete
        }
    }
}
