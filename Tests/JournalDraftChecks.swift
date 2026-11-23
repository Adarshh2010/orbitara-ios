import Foundation

@MainActor final class AuthService { static let shared = AuthService(); var accountKey = "unused-fixture" }
@MainActor final class ProfileStore { static let shared = ProfileStore(); var profile: String? }
@MainActor enum CloudBackup { static func sync(_ profile: String, expectedAccount: String) async { preconditionFailure("Unexpected cloud call") } }
@MainActor final class JournalCloudBridge { static let shared = JournalCloudBridge(); func request(owner: String) {} }

@main enum JournalDraftChecks {
    enum IOFailure: Error { case unavailable }
    static func expect(_ condition: Bool, _ message: String) { precondition(condition, message) }
    @MainActor static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("journal-fixture-" + UUID().uuidString)
        let suite = "orbitara.journal.fixture." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: suite) }
        var uid = "reader-A", failWrite = false
        var writtenURL: URL?
        var backups: [String] = []
        func make(_ directory: URL = root) -> JournalStore {
            JournalStore(directory: directory, defaults: defaults, account: { uid }, backup: { backups.append($0) }, writeData: { data, url in
                if failWrite { throw IOFailure.unavailable }
                try JournalStore.protectedWrite(data, to: url)
                writtenURL = url
            })
        }
        let store = make()
        var draft = try store.openDraft(prompt: "A real prompt", expectedAccount: uid)
        draft.entry.content = "  Words with 🌙 and newlines\nStay private  "
        draft.entry.mood = .anxious
        try store.saveDraft(draft, expectedAccount: uid)
        expect(store.entries.isEmpty && store.hasNewDraft && backups.isEmpty, "Draft became a finished/cloud entry")
        let reopened = make()
        expect(try reopened.openDraft(prompt: "A different prompt", expectedAccount: uid) == draft,
               "New draft ID/date, words, mood or original prompt did not survive reopening")
        expect(reopened.exportJSON(maxBytes: 700_000) == nil, "Draft leaked into Android backup format")

        failWrite = true
        do { try store.saveWritten(draft, expectedAccount: uid); preconditionFailure("Expected local write failure") }
        catch IOFailure.unavailable {}
        expect(store.entries.isEmpty && store.hasNewDraft, "Failed save changed memory or removed a draft")
        failWrite = false
        expect(try make().openDraft(prompt: "", expectedAccount: uid) == draft, "Failed save removed the on-disk draft")
        try store.saveWritten(draft, expectedAccount: uid)
        expect(!store.hasNewDraft && store.entries.count == 1 && store.entries[0].content == draft.entry.content.trimmingCharacters(in: .whitespacesAndNewlines),
               "Save did not atomically publish the entry and remove its draft")
        expect(backups == [uid], "Draft writes triggered cloud backup or final save did not")
        let committed = make()
        expect(!committed.hasNewDraft && committed.entries == store.entries, "Committed entry/draft state did not survive reopening")
        let export = store.exportJSON(maxBytes: 700_000)!
        let exported = try JSONSerialization.jsonObject(with: Data(export.utf8)) as! [[String: Any]]
        expect(exported.count == 1 && exported[0]["dateIso"] is String && exported[0]["moodName"] as? String == "ANXIOUS",
               "Finished-entry cloud format stopped matching Android")

        var edit = try store.openDraft(originalID: draft.entry.id, prompt: "ignored", expectedAccount: uid)
        let savedEntry = store.entries[0]
        edit.entry.content = "Editing privately"
        try store.saveDraft(edit, expectedAccount: uid)
        expect(store.entries == [savedEntry] && store.hasDraft(for: savedEntry.id), "Editing a draft overwrote the saved page")
        try store.saveWritten(edit, expectedAccount: uid)
        expect(store.entries[0].id == savedEntry.id && store.entries[0].date == savedEntry.date && !store.hasDraft(for: savedEntry.id),
               "Editing changed stable identity/date or retained the finished draft")
        var stale = try store.openDraft(originalID: savedEntry.id, prompt: "", expectedAccount: uid)
        stale.entry.content = "An old editor"
        var changed = store.entries[0]; changed.content = "Updated elsewhere"
        try store.save(changed)
        do { try store.saveWritten(stale, expectedAccount: uid); preconditionFailure("Expected edit conflict") }
        catch JournalStore.Failure.entryChanged {}
        expect(store.entries[0].content == "Updated elsewhere", "Old draft overwrote a newer saved page")
        try store.saveDraft(stale, expectedAccount: uid)
        expect(try make().openDraft(originalID: savedEntry.id, prompt: "", expectedAccount: uid) == stale,
               "Conflicting writing could not be retained and reopened as a draft")
        var unrelated = try store.openDraft(prompt: "An unrelated new page", expectedAccount: uid)
        unrelated.entry.content = "Do not remove this other draft"
        try store.saveDraft(unrelated, expectedAccount: uid)
        let copy = try store.saveCopy(stale, expectedAccount: uid)
        expect(copy.id != savedEntry.id && copy.content == stale.entry.content && store.entries.contains(changed),
               "Conflict recovery did not preserve both versions")
        expect(!store.hasDraft(for: savedEntry.id) && store.hasNewDraft,
               "Saving a conflict copy removed the wrong draft")
        try store.delete(copy.id, expectedAccount: uid)
        try store.discardDraft(originalID: nil, expectedAccount: uid)

        var deletion = try store.openDraft(originalID: savedEntry.id, prompt: "", expectedAccount: uid)
        deletion.entry.content = "Pending edit"
        try store.saveDraft(deletion, expectedAccount: uid)
        try store.delete(savedEntry.id, expectedAccount: uid)
        expect(store.entries.isEmpty && !store.hasDraft(for: savedEntry.id), "Delete retained an edit draft")
        do { try store.saveDraft(deletion, expectedAccount: uid); preconditionFailure("Expected deleted-entry conflict") }
        catch JournalStore.Failure.entryChanged {}
        store.mergeRestored(export)
        expect(store.entries.isEmpty, "Restore resurrected a locally deleted entry")

        var blank = try store.openDraft(prompt: "Blank", expectedAccount: uid); blank.entry.content = "temporary"
        try store.saveDraft(blank, expectedAccount: uid)
        blank.entry.content = " \n "
        try store.saveDraft(blank, expectedAccount: uid)
        expect(!store.hasNewDraft, "Blank new draft was retained")
        do { try store.saveWritten(blank, expectedAccount: uid); preconditionFailure("Expected blank-entry failure") }
        catch JournalStore.Failure.blankEntry {}

        var aDraft = try store.openDraft(prompt: "A's draft", expectedAccount: uid); aDraft.entry.content = "A's private words"
        try store.saveDraft(aDraft, expectedAccount: uid)
        uid = "reader-B"
        expect(store.entries.isEmpty && !store.hasNewDraft && store.loadFailed && store.exportJSON(maxBytes: 700_000) == nil,
               "Account switch exposed the previous owner's state or invented a safe empty backup")
        store.mergeRestored(export, expectedAccount: "reader-A")
        expect(store.entries.isEmpty && store.loadFailed, "An old account's restore was accepted by the next account")
        do { try store.saveDraft(aDraft, expectedAccount: "reader-A"); preconditionFailure("Expected account-change failure") }
        catch JournalStore.Failure.accountChanged {}
        store.reload()
        var bDraft = try store.openDraft(prompt: "B's draft", expectedAccount: uid); bDraft.entry.content = "B's private words"
        try store.saveDraft(bDraft, expectedAccount: uid)
        store.detach(owner: uid); uid = "local"
        expect(store.entries.isEmpty && !store.hasNewDraft && store.loadFailed,
               "Logout exposed the detached account's journal")
        uid = "reader-A"; store.reload()
        expect(try store.openDraft(prompt: "", expectedAccount: uid) == aDraft, "Logout removed another account's private draft")
        uid = "reader-B"; store.reload()
        expect(try store.openDraft(prompt: "", expectedAccount: uid) == bDraft, "Signing back in did not recover the same account's draft")
        store.clear(owner: "reader-A")
        expect(try store.openDraft(prompt: "", expectedAccount: uid) == bDraft, "Old account cleanup erased the new account's draft")
        uid = "reader-A"; store.reload()
        expect(!store.hasNewDraft && store.entries.isEmpty, "Permanent deletion did not clear the requested account")
        uid = "reader-B"; store.reload()
        expect(try store.openDraft(prompt: "", expectedAccount: uid) == bDraft, "Account-scoped draft did not survive an identity round trip")
        try store.discardDraft(originalID: nil, expectedAccount: uid)
        expect(!store.hasNewDraft && !make().hasNewDraft, "Explicit discard did not persist")

        let readable = JournalEntry(content: "A saved page survives draft damage", mood: .calm, astrologicalContext: "A prompt")
        try store.save(readable)
        let previousFile = writtenURL!
        var previousEnvelope = try JSONSerialization.jsonObject(with: Data(contentsOf: previousFile)) as! [String: Any]
        previousEnvelope["version"] = 1
        previousEnvelope.removeValue(forKey: "sync")
        try JSONSerialization.data(withJSONObject: previousEnvelope).write(to: previousFile, options: .atomic)
        store.reload()
        expect(!store.loadFailed && store.entries == [readable], "Pre-outbox version-one envelope did not reopen")
        try store.prepareSyncMigration(expectedAccount: uid)
        expect(try store.syncState(expectedAccount: uid).pending.first?.entryID == readable.id,
               "Version-one saved writing was not prepared for canonical migration")
        var damagedDraft = try store.openDraft(prompt: "Damaged draft", expectedAccount: uid)
        damagedDraft.entry.content = "Unfinished words"
        try store.saveDraft(damagedDraft, expectedAccount: uid)
        let damagedFile = writtenURL!
        var envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: damagedFile)) as! [String: Any]
        envelope["drafts"] = ["new": "damaged nested draft payload"]
        try JSONSerialization.data(withJSONObject: envelope).write(to: damagedFile, options: .atomic)
        store.reload()
        expect(!store.loadFailed && store.entries == [readable] && store.hasNewDraft,
               "A damaged nested draft hid readable saved pages")
        do { _ = try store.openDraft(prompt: "", expectedAccount: uid); preconditionFailure("Expected draft corruption") }
        catch JournalStore.Failure.corruptDraft {}
        var unaffected = readable; unaffected.content = "Saved page can still change"
        try store.save(unaffected)
        let retained = try JSONSerialization.jsonObject(with: Data(contentsOf: damagedFile)) as! [String: Any]
        expect((retained["drafts"] as? [String: String])?["new"] == "damaged nested draft payload",
               "An unrelated entry save silently threw away the damaged draft")
        try store.discardDraft(originalID: nil, expectedAccount: uid)
        expect(!store.hasNewDraft && store.entries == [unaffected], "Discarding a damaged draft changed the saved page")

        let legacyRoot = root.appendingPathComponent("legacy")
        try FileManager.default.createDirectory(at: legacyRoot, withIntermediateDirectories: true)
        let legacyFile = legacyRoot.appendingPathComponent("journal.json")
        try Data(export.utf8).write(to: legacyFile)
        defaults.set(["deleted-on-old-version"], forKey: "orbitara.journal.deletedIds")
        failWrite = true
        let failedMigration = make(legacyRoot)
        expect(failedMigration.loadFailed && FileManager.default.fileExists(atPath: legacyFile.path), "Failed migration removed the original journal")
        uid = "reader-C"
        let other = make(legacyRoot)
        expect(other.entries.isEmpty && !other.loadFailed, "Next account adopted a failed/locked legacy migration")
        uid = "reader-B"; failWrite = false; failedMigration.reload()
        expect(failedMigration.entries.count == 1 && !failedMigration.loadFailed && !FileManager.default.fileExists(atPath: legacyFile.path),
               "Original owner could not retry migration after a write failure")
        failedMigration.mergeRestored(export)
        expect(failedMigration.entries.count == 1, "Migration duplicated saved entries")
        var resurrected = exported[0]; resurrected["id"] = "deleted-on-old-version"
        let deletedBackup = String(decoding: try JSONSerialization.data(withJSONObject: [resurrected]), as: UTF8.self)
        failedMigration.mergeRestored(deletedBackup)
        expect(failedMigration.entries.count == 1, "Migration dropped legacy deletion tombstones")
        let androidFixture = #"[{"id":"android-fixture","dateIso":"2026-10-22T18:45:12.123456789","content":"Android words 🌙","moodName":"REFLECTIVE","astrologicalContext":"A shared question"}]"#
        failedMigration.mergeRestored(androidFixture)
        let androidEntry = failedMigration.entries.first { $0.id == "android-fixture" }
        expect(androidEntry?.content == "Android words 🌙" && androidEntry?.mood == .reflective && androidEntry?.astrologicalContext == "A shared question",
               "Android's fractional LocalDateTime/mood/content fixture did not restore")

        let savedReading = JournalEntry(id: "ask:fixture", content: "Saved reading", mood: .calm, astrologicalContext: "A reading")
        try failedMigration.save(savedReading)
        do { _ = try failedMigration.openDraft(originalID: savedReading.id, prompt: "", expectedAccount: uid); preconditionFailure("Expected read-only saved reading") }
        catch JournalStore.Failure.readOnlyReading {}
        let protectedFiles = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!.allObjects.compactMap { $0 as? URL }
        expect(protectedFiles.filter { $0.lastPathComponent == "journal.json" }.allSatisfy { !$0.path.contains("reader-") },
               "Account identifiers leaked into file names")
        let order = ["a", "b", "c"]
        expect(JournalPagePolicy.selection("b", before: order, after: ["new", "a", "b", "c"]) == "b", "Sync moved an open page")
        expect(JournalPagePolicy.selection("b", before: order, after: ["a", "c"]) == "c", "Deleting a middle page should keep its position")
        expect(JournalPagePolicy.selection("c", before: order, after: ["a", "b"]) == "b", "Deleting the last page should select its neighbor")
        expect(JournalPagePolicy.selection("a", before: order, after: []) == nil, "No page can be selected in an empty journal")
        let cafe = JournalEntry(id: "page", content: "Read at the cafe\u{301}", mood: .calm, astrologicalContext: "A quiet morning")
        let saved = JournalEntry(id: "ask:reading", content: "A quiet reply", mood: .reflective, astrologicalContext: "Evening question")
        let journal = [saved, cafe]
        expect(JournalPagePolicy.Filter(query: "CAFÉ\u{a0}morning").entries(in: journal).map(\.id) == ["page"],
               "Search should combine normalized words and prompts")
        expect(JournalPagePolicy.Filter(query: "quiet", kind: .readings).entries(in: journal).map(\.id) == ["ask:reading"],
               "Only saved readings should match the reading filter")
        expect(JournalPagePolicy.Filter(kind: .written).entries(in: journal).map(\.id) == ["page"],
               "Only journal writing should match the written filter")
        expect(JournalPagePolicy.Filter(query: "quiet missing").entries(in: journal).isEmpty,
               "Every query term must match")
        let draftText = JournalPagePolicy.reflectionDraft("Line one 🌙\n\nLine two", savedReading: false)
        expect(draftText.contains("Line one 🌙\n\nLine two") && !draftText.contains("…"), "Short drafts should keep paragraphs")
        let manyWords = JournalPagePolicy.reflectionDraft(String(repeating: "word ", count: 1_000), savedReading: true)
        expect(manyWords.split(whereSeparator: \.isWhitespace).count < 300 && manyWords.contains("…") && manyWords.contains("verified facts"),
               "Saved reading drafts must keep their qualifier and fit the free plan's word limit")
        let clusters = JournalPagePolicy.reflectionDraft(String(repeating: "👩🏾‍🚀", count: 6_000), savedReading: false)
        expect(clusters.utf16.count <= 6_000 && clusters.contains("👩🏾‍🚀…"), "Drafts must fit the server's UTF-16 limit without splitting graphemes")
        print("Journal checks passed: real-file draft recovery, atomic save/failure, conflicts/copy, corrupt drafts, deletion/tombstones, account isolation, logout/relogin, permanent cleanup, legacy migration/retry and unchanged Android export. No real journal or cloud operation was used.")
    }
}
