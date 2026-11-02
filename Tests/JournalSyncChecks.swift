import CryptoKit
import Foundation

@MainActor final class AuthService { static let shared = AuthService(); var accountKey = "unused" }
@MainActor final class ProfileStore { static let shared = ProfileStore(); var profile: String? }
@MainActor enum CloudBackup { static func sync(_ profile: String, expectedAccount: String) async { preconditionFailure("Unexpected cloud call") } }
@MainActor final class JournalCloudBridge { static let shared = JournalCloudBridge(); func request(owner: String) {} }

@MainActor private final class CloudFixture: JournalCloudClient {
    enum Failure: Error { case offline }
    var legacyText: String?
    var failUpload = false
    var uploads: [JournalMutation] = []
    var pages: [JournalCloudPage] = []
    var bodies: [String: String] = [:]
    var queries: [(JournalCheckpoint?, JournalCloudCursor?)] = []
    var onUpload: ((JournalMutation) -> Void)?
    var onPayload: (() -> Void)?
    var holdUpload = false
    var waiting: CheckedContinuation<Void, Never>?
    var lease: JournalSyncLease?
    func legacy(owner: String, lease: JournalSyncLease) async throws -> String? { legacyText }
    func upload(_ operation: JournalMutation, owner: String, lease: JournalSyncLease) async throws -> String {
        uploads.append(operation); self.lease = lease; onUpload?(operation)
        if holdUpload { await withCheckedContinuation { waiting = $0 } }
        if failUpload { throw Failure.offline }
        return operation.revisionID
    }
    func page(owner: String, since: JournalCheckpoint?, after: JournalCloudCursor?, lease: JournalSyncLease) async throws -> JournalCloudPage {
        queries.append((since, after))
        return pages.isEmpty ? JournalCloudPage(heads: [], next: nil) : pages.removeFirst()
    }
    func payload(_ head: JournalCloudHead, owner: String, lease: JournalSyncLease) async throws -> String {
        onPayload?(); onPayload = nil
        guard let body = bodies[head.entryID] else { throw Failure.offline }
        return body
    }
    func release() { holdUpload = false; let continuation = waiting; waiting = nil; continuation?.resume() }
}

@main enum JournalSyncChecks {
    static func expect(_ condition: Bool, _ message: String) { precondition(condition, message) }
    static func hash(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("journal-sync-fixture-" + UUID().uuidString)
        let suite = "orbitara.journal-sync.fixture." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: suite) }
        var owner = "reader-A", failWrite = false
        func store(_ name: String) -> JournalStore {
            JournalStore(directory: root.appendingPathComponent(name), defaults: defaults, account: { owner }, writeData: { bytes, url in
                if failWrite { throw CloudFixture.Failure.offline }
                try JournalStore.protectedWrite(bytes, to: url)
            })
        }
        func coordinator(_ store: JournalStore, _ client: CloudFixture) -> JournalSyncCoordinator {
            JournalSyncCoordinator(store: store, client: client, account: { owner == "local" ? nil : owner })
        }
        let durable = store("durable")
        let original = JournalEntry(content: "Original private words", mood: .calm, astrologicalContext: "Prompt")
        try durable.save(original)
        let first = try durable.syncState(expectedAccount: owner).pending[0]
        expect(try store("durable").syncState(expectedAccount: owner).pending == [first], "Outbox did not survive reopening")
        var newer = original; newer.content = "Newer private words"
        failWrite = true
        do { try durable.save(newer); preconditionFailure("Expected atomic write failure") } catch CloudFixture.Failure.offline {}
        let afterFailure = try durable.syncState(expectedAccount: owner)
        expect(durable.entries == [original] && afterFailure.pending == [first], "Failed local save queued an unpublished version")
        failWrite = false
        try durable.save(newer)
        let second = try durable.syncState(expectedAccount: owner).pending[1]
        try durable.acknowledge(first, headRevision: first.revisionID, expectedAccount: owner)
        expect(try durable.syncState(expectedAccount: owner).pending == [second], "Acknowledgement removed a newer local version")
        try durable.applyCloud(id: original.id, revision: first.revisionID, entry: original, expectedAccount: owner)
        expect(durable.entries == [newer], "Cloud pull overwrote a still-pending edit")
        let draft = try durable.openDraft(prompt: "New private draft", expectedAccount: owner)
        var writing = draft; writing.entry.content = "Not ready for cloud"
        try durable.saveDraft(writing, expectedAccount: owner)
        expect(try durable.syncState(expectedAccount: owner).pending == [second], "An unfinished draft entered the cloud outbox")

        let client = CloudFixture(), sync = coordinator(durable, client)
        client.failUpload = true
        expect(await sync.synchronize(owner: owner) == .retry, "Offline upload was reported as successful")
        expect(try durable.syncState(expectedAccount: owner).pending == [second], "Offline upload lost its durable operation")
        client.failUpload = false
        expect(await sync.synchronize(owner: owner) == .success, "Pending operation did not retry")
        expect(client.uploads.map(\.revisionID) == [second.revisionID, second.revisionID], "Retry changed the immutable revision ID")
        expect(try durable.syncState(expectedAccount: owner).pending.isEmpty, "Successful upload was not acknowledged")
        expect(durable.hasNewDraft, "Cloud sync removed a private local draft")

        let migrating = store("migration"), migrationClient = CloudFixture()
        migrationClient.legacyText = try JournalStore.cloudPayload(original)
        let migratingSync = coordinator(migrating, migrationClient)
        expect(await migratingSync.synchronize(owner: owner) == .success, "Legacy migration did not complete")
        expect(migrating.entries.first?.id == original.id && migrating.entries.first?.content == original.content && migrationClient.uploads.count == 1 && migrationClient.uploads[0].migration,
               "Legacy entry was not queued as a protected migration")
        expect(try migrating.syncState(expectedAccount: owner).migrated, "Migration marker was not durable")
        migrationClient.legacyText = "invalid legacy snapshot"
        expect(await migratingSync.synchronize(owner: owner) == .success && migrationClient.uploads.count == 1,
               "Malformed legacy snapshot blocked healthy canonical recovery or repeated migration")

        let pulling = store("pull"), pullClient = CloudFixture(), pullSync = coordinator(pulling, pullClient)
        let stamp = JournalCheckpoint(seconds: 1_800_000_000, nanoseconds: 123)
        let other = JournalEntry(content: "Words from another phone 🌙", mood: .radiant, astrologicalContext: "A question")
        let body = try JournalStore.cloudPayload(other)
        let head = JournalCloudHead(key: hash(other.id), entryID: other.id, revisionID: "revision_remote", deleted: false,
            chunkCount: 1, payloadHash: hash(body), updatedAt: stamp)
        let cursor = JournalCloudCursor(seconds: stamp.seconds, nanoseconds: stamp.nanoseconds, documentID: head.key)
        let deleted = JournalCloudHead(key: hash("removed"), entryID: "removed", revisionID: "revision_deleted", deleted: true,
            chunkCount: 0, payloadHash: hash(""), updatedAt: stamp)
        pullClient.bodies[other.id] = body
        pullClient.pages = [JournalCloudPage(heads: [head], next: cursor), JournalCloudPage(heads: [deleted], next: nil)]
        expect(await pullSync.synchronize(owner: owner) == .success, "Paged canonical pull failed")
        expect(pulling.entries.count == 1 && pulling.entries[0].content == other.content, "Canonical content did not recover")
        expect(try pulling.syncState(expectedAccount: owner).checkpoint == stamp, "Checkpoint did not retain timestamp nanoseconds")
        expect(pullClient.queries.count == 2 && pullClient.queries[1].1 == cursor, "Timestamp/document-ID pagination was not continued")
        pullClient.pages = [JournalCloudPage(heads: [head], next: nil)]
        expect(await pullSync.synchronize(owner: owner) == .success && pullClient.queries.last!.0 == stamp,
               "Incremental pull did not retain the inclusive checkpoint")
        var typedDuringPull = pulling.entries[0]; typedDuringPull.content = "A newer edit arrived during cloud download"
        pullClient.onPayload = { try! pulling.save(typedDuringPull) }
        pullClient.pages = [JournalCloudPage(heads: [head], next: nil)]
        expect(await pullSync.synchronize(owner: owner) == .success, "Cloud pass did not settle around a newer local edit")
        expect(pulling.entries == [typedDuringPull], "Download completion overwrote an edit created while it was in flight")
        expect(try pulling.syncState(expectedAccount: owner).pending.count == 1, "Download completion acknowledged writing it never uploaded")

        // An incomplete cloud page cannot advance the checkpoint beyond unverified writing.
        let damaged = store("damaged"), damagedClient = CloudFixture(), damagedSync = coordinator(damaged, damagedClient)
        damagedClient.bodies[other.id] = body + "tampering"
        damagedClient.pages = [JournalCloudPage(heads: [head], next: nil)]
        expect(await damagedSync.synchronize(owner: owner) == .retry, "Damaged payload was accepted")
        let afterDamage = try damaged.syncState(expectedAccount: owner)
        expect(damaged.entries.isEmpty && afterDamage.checkpoint == nil,
               "Hash failure changed local writing or skipped future recovery")
        var invalidDate = try JSONSerialization.jsonObject(with: Data(body.utf8)) as! [[String: Any]]
        invalidDate[0]["dateIso"] = "not-a-date"
        let invalidBody = String(decoding: try JSONSerialization.data(withJSONObject: invalidDate), as: UTF8.self)
        let invalidHead = JournalCloudHead(key: head.key, entryID: head.entryID, revisionID: head.revisionID,
            deleted: false, chunkCount: 1, payloadHash: hash(invalidBody), updatedAt: stamp)
        damagedClient.bodies[other.id] = invalidBody
        damagedClient.pages = [JournalCloudPage(heads: [invalidHead], next: nil)]
        expect(await damagedSync.synchronize(owner: owner) == .retry && damaged.entries.isEmpty,
               "A malformed cloud date invented a current-date journal entry")

        // Late upload completion after A -> B -> A is still stale even though UID matches again.
        let racing = store("race"), raceClient = CloudFixture(), raceSync = coordinator(racing, raceClient)
        try racing.save(original); let racingOperation = try racing.syncState(expectedAccount: owner).pending[0]
        raceClient.holdUpload = true
        let running = Task { await raceSync.synchronize(owner: "reader-A") }
        for _ in 0..<1000 { if raceClient.waiting != nil { break }; await Task.yield() }
        expect(raceClient.waiting != nil, "Delayed upload fixture did not start")
        expect(await raceSync.synchronize(owner: owner) == .busy, "Duplicate synchronization was not coalesced")
        raceSync.cancel(); owner = "reader-B"; racing.reload()
        owner = "reader-A"; racing.reload(); raceClient.release()
        expect(await running.value == .obsolete && raceClient.lease?.isActive == false, "Old lease survived logout-login")
        expect(try racing.syncState(expectedAccount: owner).pending == [racingOperation], "Late completion acknowledged another session's outbox")

        // A remote removal preserves an unfinished edit as a recoverable orphan, rather than
        // silently resurrecting the removed page or hiding the reader's unfinished words.
        let orphan = store("orphan")
        try orphan.save(original)
        let orphanOperation = try orphan.syncState(expectedAccount: owner).pending[0]
        try orphan.acknowledge(orphanOperation, headRevision: orphanOperation.revisionID, expectedAccount: owner)
        var unfinished = try orphan.openDraft(originalID: original.id, prompt: "", expectedAccount: owner)
        unfinished.entry.content = "Still writing when the other phone removed the page"
        try orphan.saveDraft(unfinished, expectedAccount: owner)
        try orphan.applyCloud(id: original.id, revision: "remote_removal", entry: nil, expectedAccount: owner)
        expect(orphan.entries.isEmpty && orphan.orphanedDraftIDs == [original.id], "Remote removal hid or overwrote an unfinished edit")
        let recovered = try orphan.openDraft(originalID: original.id, prompt: "", expectedAccount: owner)
        expect(recovered == unfinished, "Recoverable edit lost its baseline or writing")
        try orphan.saveDraft(recovered, expectedAccount: owner)
        do { try orphan.saveWritten(recovered, expectedAccount: owner); preconditionFailure("Expected deleted-original conflict") }
        catch JournalStore.Failure.entryChanged {}
        let copy = try orphan.saveCopy(recovered, expectedAccount: owner)
        expect(copy.id != original.id && orphan.entries == [copy] && orphan.orphanedDraftIDs.isEmpty,
               "Explicit conflict recovery did not create a separate page")
        if CommandLine.arguments.count > 1 {
            struct WireFixture: Encodable { let payload: String; let hash: String; let entryID: String }
            let large = JournalEntry(content: String(repeating: "🌙 हिन्दी 日本語 العربية\n", count: 30_000), mood: .reflective, astrologicalContext: "A long private page")
            let fixtures = try [original, other, large].map { entry in
                let payload = try JournalStore.cloudPayload(entry)
                return WireFixture(payload: payload, hash: hash(payload), entryID: entry.id)
            }
            expect(fixtures.last!.payload.utf8.count > 700_000, "Large-page fixture did not exceed the old whole-backup limit")
            try JSONEncoder().encode(fixtures).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
        print("Journal sync checks passed: durable outbox and atomic failure, exact acknowledgements, draft exclusion, retry IDs, migration, paged/checkpoint recovery, integrity failure, cancelled ABA sessions and orphan draft recovery. All transport was fake and all files temporary.")
    }
}
