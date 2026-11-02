import CryptoKit
import FirebaseAuth
import FirebaseFirestore
import Foundation
import OrbitaraCore

/// Same Firestore revisions/chunks/head protocol as Android; no private writing is logged.
@MainActor struct FirestoreJournalClient: JournalCloudClient {
    private static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private static func validRevision(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 100 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_-".contains($0)) }
    }
    private static func check(_ owner: String, lease: JournalSyncLease) throws {
        try Task.checkCancellation()
        guard lease.isActive, let user = Auth.auth().currentUser, !user.isAnonymous,
              user.uid == owner, AuthService.shared.isSignedIn, AuthService.shared.accountKey == owner else { throw CancellationError() }
    }
    private func root(_ owner: String) -> DocumentReference { Firestore.firestore().collection("users").document(owner) }

    func legacy(owner: String, lease: JournalSyncLease) async throws -> String? {
        try Self.check(owner, lease: lease)
        let document = try await root(owner).collection("backups").document("latest").getDocument(source: .server)
        try Self.check(owner, lease: lease)
        return document.get("journal") as? String
    }
    func upload(_ operation: JournalMutation, owner: String, lease: JournalSyncLease) async throws -> String {
        try Self.check(owner, lease: lease)
        guard !operation.entryID.isEmpty, operation.entryID.utf16.count <= 1024,
              Self.validRevision(operation.revisionID) else { throw CocoaError(.fileReadCorruptFile) }
        let summary = try? JournalStore.cloudSummary(operation.payload, expectedID: operation.entryID)
        guard operation.deleted || summary != nil else { throw CocoaError(.fileReadCorruptFile) }
        if !operation.deleted { _ = try JournalStore.cloudEntry(operation.payload, expectedID: operation.entryID) }
        let text = operation.deleted ? "" : operation.payload
        let parts = JournalSyncPolicy.shared.chunks(text: text)
        guard parts.count <= 100_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        let db = Firestore.firestore(), ref = root(owner).collection("journal").document(Self.hash(operation.entryID))
        let version = ref.collection("versions").document(operation.revisionID)
        for start in stride(from: 0, to: parts.count, by: 20) {
            try Self.check(owner, lease: lease)
            let batch = db.batch()
            for index in start ..< min(start + 20, parts.count) {
                batch.setData(["text": parts[index]], forDocument: version.collection("chunks").document(String(index)))
            }
            try await batch.commit()
            try Self.check(owner, lease: lease)
        }
        let data: [String: Any] = ["formatVersion": 1, "entryId": operation.entryID, "revisionId": operation.revisionID,
            "deleted": operation.deleted, "chunkCount": parts.count, "payloadHash": Self.hash(text),
            "dateIso": summary?.date ?? "", "moodName": summary?.mood ?? "", "excerpt": operation.deleted ? "" : summary?.excerpt ?? "",
            "origin": "app", "updatedAt": FieldValue.serverTimestamp()]
        try Self.check(owner, lease: lease)
        let result = try await db.runTransaction { transaction, errorPointer -> Any? in
            guard lease.isActive, let user = Auth.auth().currentUser, user.uid == owner, !user.isAnonymous else {
                errorPointer?.pointee = NSError(domain: "Orbitara.Journal", code: 1)
                return nil
            }
            do {
                let seen = try transaction.getDocument(version), before = try transaction.getDocument(ref)
                if !seen.exists { transaction.setData(data, forDocument: version) }
                let publish = JournalSyncPolicy.shared.shouldPublish(migration: operation.migration,
                    revisionExists: seen.exists, headExists: before.exists, headOrigin: before.get("origin") as? String)
                if publish { transaction.setData(data, forDocument: ref) }
                return publish ? operation.revisionID : before.get("revisionId") as? String ?? operation.revisionID
            } catch { errorPointer?.pointee = error as NSError; return nil }
        }
        try Self.check(owner, lease: lease)
        guard let revision = result as? String, Self.validRevision(revision) else { throw CocoaError(.fileReadCorruptFile) }
        return revision
    }
    func page(owner: String, since: JournalCheckpoint?, after: JournalCloudCursor?, lease: JournalSyncLease) async throws -> JournalCloudPage {
        try Self.check(owner, lease: lease)
        var query: Query = root(owner).collection("journal").order(by: "updatedAt").order(by: FieldPath.documentID()).limit(to: 100)
        if let since, since.isValid { query = query.whereField("updatedAt", isGreaterThanOrEqualTo: Timestamp(seconds: since.seconds, nanoseconds: since.nanoseconds)) }
        if let after {
            guard after.checkpoint.isValid else { throw CocoaError(.fileReadCorruptFile) }
            query = query.start(after: [Timestamp(seconds: after.seconds, nanoseconds: after.nanoseconds), after.documentID])
        }
        let snapshot = try await query.getDocuments(source: .server)
        try Self.check(owner, lease: lease)
        let heads = try snapshot.documents.map(Self.head)
        let next = heads.count == 100 ? heads.last.map { JournalCloudCursor(seconds: $0.updatedAt.seconds,
            nanoseconds: $0.updatedAt.nanoseconds, documentID: $0.key) } : nil
        return JournalCloudPage(heads: heads, next: next)
    }
    private static func head(_ document: QueryDocumentSnapshot) throws -> JournalCloudHead {
        let data = document.data()
        guard let id = data["entryId"] as? String, !id.isEmpty, id.utf16.count <= 1024, hash(id) == document.documentID,
              let revision = data["revisionId"] as? String, validRevision(revision), data["formatVersion"] as? Int == 1,
              let deleted = data["deleted"] as? Bool, let count = data["chunkCount"] as? Int, (0 ... 100_000).contains(count),
              deleted ? count == 0 : count > 0,
              let digest = data["payloadHash"] as? String, digest.utf8.count == 64,
              digest.allSatisfy({ "0123456789abcdef".contains($0) }),
              let timestamp = data["updatedAt"] as? Timestamp else { throw CocoaError(.fileReadCorruptFile) }
        return JournalCloudHead(key: document.documentID, entryID: id, revisionID: revision, deleted: deleted,
            chunkCount: count, payloadHash: digest, updatedAt: JournalCheckpoint(seconds: timestamp.seconds, nanoseconds: timestamp.nanoseconds))
    }
    func payload(_ head: JournalCloudHead, owner: String, lease: JournalSyncLease) async throws -> String {
        guard !head.deleted, (1 ... 100_000).contains(head.chunkCount), head.key == Self.hash(head.entryID),
              Self.validRevision(head.revisionID) else { throw CocoaError(.fileReadCorruptFile) }
        let chunks = root(owner).collection("journal").document(head.key).collection("versions").document(head.revisionID).collection("chunks")
        var text = ""
        for index in 0 ..< head.chunkCount {
            try Self.check(owner, lease: lease)
            let part = try await chunks.document(String(index)).getDocument(source: .server)
            try Self.check(owner, lease: lease)
            guard let value = part.get("text") as? String else { throw CocoaError(.fileReadCorruptFile) }
            text += value
        }
        return text
    }
}
