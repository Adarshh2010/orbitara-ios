import CryptoKit
import Foundation
import Observation

/// How the reader felt, as words (Android: CosmicMood, same names and labels).
nonisolated enum JournalMood: String, Codable, CaseIterable, Sendable {
    case radiant = "RADIANT", calm = "CALM", anxious = "ANXIOUS", low = "LOW", reflective = "REFLECTIVE"

    var label: String {
        switch self {
        case .radiant: "Happy"
        case .calm: "Calm"
        case .anxious: "Stressed"
        case .low: "Sad"
        case .reflective: "Mixed"
        }
    }
}

/// One journal entry (Android: JournalEntry). Entries whose id starts with "ask:" are readings
/// saved from Ask.
nonisolated struct JournalEntry: Identifiable, Equatable, Codable, Sendable {
    var id = UUID().uuidString.lowercased()
    var date = Date()
    var content: String
    var mood: JournalMood
    /// The question the entry answers, or the reading's context.
    var astrologicalContext: String

    var isSavedReading: Bool { id.hasPrefix("ask:") }
}

/// The journal on this phone (Android: data/JournalManager.kt). The reader's own words, so it is
/// kept in protected account-bound files. Finished entries export the same JSON Android writes,
/// so the cloud backup carries them between phones while unfinished drafts stay local.
@MainActor @Observable
final class JournalStore {
    static let shared = JournalStore(directory: FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appending(path: "Journal"),
        defaults: .standard, account: { AuthService.shared.accountKey }, backup: { owner in
            JournalCloudBridge.shared.request(owner: owner)
            if let profile = ProfileStore.shared.profile {
                Task { await CloudBackup.sync(profile, expectedAccount: owner) }
            }
        })

    enum Failure: Error { case accountChanged, entryChanged, readOnlyReading, corruptDraft, blankEntry }
    struct Draft: Codable, Equatable {
        var entry: JournalEntry
        let original: JournalEntry?
    }
    private struct State: Codable {
        var version = 2
        let ownerTag: String
        var entries: [JournalEntry] = []
        var deletedIds: Set<String> = []
        // A damaged draft payload must not hide otherwise readable saved pages. Keep its raw
        // bytes unchanged until the reader explicitly discards it or a successful edit replaces it.
        var drafts: [String: String] = [:]
        var sync: JournalSyncState?
    }
    @ObservationIgnored private let directory: URL?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let account: () -> String
    @ObservationIgnored private let backup: (String) -> Void
    @ObservationIgnored private let writeData: (Data, URL) throws -> Void
    private var owner = ""
    private var state = State(ownerTag: "")
    private var failed = false
    private static let deletedKey = "orbitara.journal.deletedIds"
    private static let migrationKey = "orbitara.journal.legacyOwnerTag"

    var entries: [JournalEntry] { owner == account() ? state.entries : [] }
    /// Also prevents a backup from inventing an empty journal before the next owner is loaded.
    var loadFailed: Bool { owner != account() || failed }
    var hasNewDraft: Bool { hasDraft(for: nil) }
    var pendingSyncCount: Int { owner == account() ? state.sync?.pending.count ?? 0 : 0 }

    init(directory: URL?, defaults: UserDefaults, account: @escaping () -> String,
         backup: @escaping (String) -> Void = { _ in },
         writeData: @escaping (Data, URL) throws -> Void = JournalStore.protectedWrite) {
        self.directory = directory; self.defaults = defaults; self.account = account
        self.backup = backup; self.writeData = writeData
        reload()
    }
    private static func tag(_ owner: String) -> String {
        SHA256.hash(data: Data(owner.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private func file(_ owner: String) -> URL? {
        directory?.appending(path: "Accounts/" + Self.tag(owner) + "/journal.json")
    }
    private var legacyFile: URL? { directory?.appending(path: "journal.json") }
    private static func draftKey(_ id: String?) -> String { id.map { "entry:" + $0 } ?? "new" }

    func reload() {
        owner = account(); state = State(ownerTag: Self.tag(owner)); failed = false
        guard let url = file(owner) else { failed = true; return }
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                let restored = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
                guard [1, 2].contains(restored.version), restored.ownerTag == Self.tag(owner) else { throw CocoaError(.fileReadCorruptFile) }
                state = restored
                state.version = 2
                state.entries.sort { $0.date > $1.date }
            } else if let legacyFile, FileManager.default.fileExists(atPath: legacyFile.path) {
                let claim = defaults.string(forKey: Self.migrationKey)
                guard claim == nil || claim == Self.tag(owner) else { return }
                // Claim before reading/committing: a locked file or interrupted migration must
                // never be adopted by the next account. Retain the original until commit succeeds.
                defaults.set(Self.tag(owner), forKey: Self.migrationKey)
                let list = try Self.decode(Data(contentsOf: legacyFile))
                let migrated = State(ownerTag: Self.tag(owner), entries: list.sorted { $0.date > $1.date },
                    deletedIds: Set(defaults.stringArray(forKey: Self.deletedKey) ?? []))
                try commit(migrated, backup: false)
                try? FileManager.default.removeItem(at: legacyFile)
                defaults.removeObject(forKey: Self.deletedKey)
            }
        } catch { failed = true }
    }
    private func requireAccount(_ expected: String? = nil) throws {
        guard expected == nil || expected == account() else { throw Failure.accountChanged }
        if owner != account() { reload() }
        guard !failed else { throw CocoaError(.fileReadCorruptFile) }
    }

    /// Existing saved-reading and daily-practice callers keep their Android-compatible entries.
    func save(_ entry: JournalEntry) throws {
        try requireAccount()
        var next = state
        next.deletedIds.remove(entry.id)
        next.entries = [entry] + next.entries.filter { $0.id != entry.id }
        try enqueue(entry, id: entry.id, in: &next)
        try commit(next)
    }
    func delete(_ id: String, expectedAccount: String? = nil) throws {
        try requireAccount(expectedAccount)
        var next = state
        let original = state.entries.first { $0.id == id }
        next.deletedIds.insert(id); next.entries.removeAll { $0.id == id }
        next.drafts.removeValue(forKey: Self.draftKey(id))
        try enqueue(original, id: id, deleted: true, in: &next)
        try commit(next)
    }
    func hasDraft(for originalID: String?) -> Bool {
        owner == account() && !failed && state.drafts[Self.draftKey(originalID)] != nil
    }
    var orphanedDraftIDs: [String] {
        guard owner == account(), !failed else { return [] }
        let ids = Set(state.entries.map(\.id))
        return state.drafts.keys.filter { $0.hasPrefix("entry:") }
            .map { String($0.dropFirst(6)) }.filter { !ids.contains($0) }.sorted()
    }
    func openDraft(originalID: String? = nil, prompt: String, expectedAccount: String) throws -> Draft {
        try requireAccount(expectedAccount)
        let original = originalID.flatMap { id in state.entries.first { $0.id == id } }
        if originalID != nil, original == nil, state.drafts[Self.draftKey(originalID)] == nil { throw Failure.entryChanged }
        if original?.isSavedReading == true { throw Failure.readOnlyReading }
        if let raw = state.drafts[Self.draftKey(originalID)] {
            guard let draft = try? JSONDecoder().decode(Draft.self, from: Data(raw.utf8)) else { throw Failure.corruptDraft }
            guard draft.original?.id == originalID else { throw Failure.corruptDraft }
            try validate(draft.entry, original: draft.original, allowChangedOriginal: true, allowMissingOriginal: true)
            return draft
        }
        return Draft(entry: original ?? JournalEntry(content: "", mood: .reflective, astrologicalContext: prompt), original: original)
    }
    func saveDraft(_ draft: Draft, expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        try validate(draft.entry, original: draft.original, allowChangedOriginal: true,
                     allowMissingOriginal: state.drafts[Self.draftKey(draft.original?.id)] != nil)
        var next = state
        let key = Self.draftKey(draft.original?.id)
        if draft.entry.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { next.drafts.removeValue(forKey: key) }
        else { next.drafts[key] = String(decoding: try JSONEncoder().encode(draft), as: UTF8.self) }
        try commit(next, backup: false)
    }
    func discardDraft(originalID: String?, expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        var next = state
        next.drafts.removeValue(forKey: Self.draftKey(originalID))
        try commit(next, backup: false)
    }
    /// Entry publication and draft removal are one protected atomic file replacement. A failed
    /// write leaves both memory and the previous on-disk entry/draft untouched.
    func saveWritten(_ draft: Draft, expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        try validate(draft.entry, original: draft.original)
        var entry = draft.entry
        entry.content = entry.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entry.content.isEmpty else { throw Failure.blankEntry }
        var next = state
        next.entries = [entry] + next.entries.filter { $0.id != entry.id }
        next.deletedIds.remove(entry.id)
        next.drafts.removeValue(forKey: Self.draftKey(draft.original?.id))
        try enqueue(entry, id: entry.id, in: &next)
        try commit(next)
    }
    /// Explicit conflict recovery keeps the newer saved page and any unrelated new-entry draft.
    func saveCopy(_ draft: Draft, expectedAccount: String) throws -> JournalEntry {
        try requireAccount(expectedAccount)
        guard let original = draft.original, !original.isSavedReading,
              draft.entry.id == original.id, draft.entry.date == original.date else { throw Failure.entryChanged }
        var copy = draft.entry
        copy.id = UUID().uuidString.lowercased(); copy.date = .now
        copy.content = copy.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !copy.content.isEmpty else { throw Failure.blankEntry }
        var next = state
        next.entries.insert(copy, at: 0)
        next.drafts.removeValue(forKey: Self.draftKey(original.id))
        try enqueue(copy, id: copy.id, in: &next)
        try commit(next)
        return copy
    }
    private func validate(_ entry: JournalEntry, original: JournalEntry?, allowChangedOriginal: Bool = false,
                          allowMissingOriginal: Bool = false) throws {
        guard !entry.isSavedReading else { throw Failure.readOnlyReading }
        if let original {
            guard entry.id == original.id, entry.date == original.date else { throw Failure.entryChanged }
            if let current = state.entries.first(where: { $0.id == original.id }) {
                guard allowChangedOriginal || current == original else { throw Failure.entryChanged }
            } else if !allowMissingOriginal { throw Failure.entryChanged }
        } else if state.entries.contains(where: { $0.id == entry.id }) || state.deletedIds.contains(entry.id) {
            throw Failure.entryChanged
        }
    }

    private func enqueue(_ entry: JournalEntry?, id: String, deleted: Bool = false,
                         migration: Bool = false, in next: inout State) throws {
        let payload = String(decoding: try Self.encode(entry.map { [$0] } ?? []), as: UTF8.self)
        var sync = next.sync ?? JournalSyncState()
        sync.pending.append(JournalMutation(entryID: id, payload: payload, deleted: deleted, migration: migration))
        next.sync = sync
    }
    func syncState(expectedAccount: String) throws -> JournalSyncState {
        try requireAccount(expectedAccount)
        return state.sync ?? JournalSyncState()
    }
    func prepareSyncMigration(expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        guard state.sync?.migrated != true else { return }
        var next = state
        let queued = Set((next.sync?.pending ?? []).map(\.entryID))
        for entry in state.entries where !queued.contains(entry.id) {
            try enqueue(entry, id: entry.id, migration: true, in: &next)
        }
        for id in state.deletedIds where !queued.contains(id) {
            try enqueue(nil, id: id, deleted: true, migration: true, in: &next)
        }
        var sync = next.sync ?? JournalSyncState(); sync.migrated = true; next.sync = sync
        try commit(next, backup: false)
    }
    func acknowledge(_ operation: JournalMutation, headRevision: String, expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        var next = state, sync = state.sync ?? JournalSyncState()
        guard sync.pending.contains(where: { $0.revisionID == operation.revisionID }) else { return }
        sync.pending.removeAll { $0.revisionID == operation.revisionID }
        sync.acknowledgements[operation.entryID] = headRevision; next.sync = sync
        try commit(next, backup: false)
    }
    func applyCloud(id: String, revision: String, entry: JournalEntry?, expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        var next = state, sync = state.sync ?? JournalSyncState()
        guard !sync.pending.contains(where: { $0.entryID == id }) else { return }
        guard entry == nil || entry?.id == id else { throw CocoaError(.fileReadCorruptFile) }
        next.entries.removeAll { $0.id == id }
        if let entry { next.entries.append(entry); next.deletedIds.remove(id) }
        else { next.deletedIds.insert(id) }
        sync.acknowledgements[id] = revision; next.sync = sync
        // Keep a private unfinished edit when another device removes the saved original.
        try commit(next, backup: false)
    }
    func saveCheckpoint(_ checkpoint: JournalCheckpoint, expectedAccount: String) throws {
        try requireAccount(expectedAccount)
        var next = state, sync = state.sync ?? JournalSyncState()
        let previous = sync.checkpoint?.isValid == true ? sync.checkpoint : nil
        sync.checkpoint = max(previous ?? checkpoint, checkpoint); next.sync = sync
        try commit(next, backup: false)
    }
    static func cloudPayload(_ entry: JournalEntry) throws -> String {
        String(decoding: try Self.encode([entry]), as: UTF8.self)
    }
    static func cloudEntry(_ payload: String, expectedID: String) throws -> JournalEntry {
        let list = try Self.decode(Data(payload.utf8))
        guard list.count == 1, list[0].id == expectedID else { throw CocoaError(.fileReadCorruptFile) }
        return list[0]
    }
    static func cloudSummary(_ payload: String, expectedID: String) throws -> (date: String, mood: String, excerpt: String) {
        let list = try JSONDecoder().decode([Stored].self, from: Data(payload.utf8))
        guard list.count == 1, list[0].id == expectedID else { throw CocoaError(.fileReadCorruptFile) }
        // Match Android's UTF-16 excerpt budget without storing the complete text in metadata.
        let excerpt = String(decoding: Array(list[0].content.utf16.prefix(240)), as: UTF16.self)
        return (list[0].dateIso, list[0].moodName, excerpt)
    }

    /// Drafts stay on this phone; only finished entries use Android's cloud-backup JSON format.
    func exportJSON(maxBytes: Int) -> String? {
        guard !loadFailed, !state.entries.isEmpty else { return nil }
        var kept = state.entries
        while !kept.isEmpty {
            if let data = try? Self.encode(kept), data.count <= maxBytes { return String(data: data, encoding: .utf8) }
            kept.removeLast()
        }
        return nil
    }
    func mergeRestored(_ json: String, expectedAccount: String? = nil) {
        do { try requireAccount(expectedAccount) } catch { return }
        _ = try? mergeLegacyForSync(json, expectedAccount: account())
    }
    @discardableResult func mergeLegacyForSync(_ json: String, expectedAccount: String) throws -> Bool {
        try requireAccount(expectedAccount)
        guard let restored = try? Self.decode(Data(json.utf8)) else { return false }
        let local = Set(state.entries.map(\.id))
        let added = restored.filter { !local.contains($0.id) && !state.deletedIds.contains($0.id) }
        guard !added.isEmpty else { return true }
        var next = state; next.entries += added
        try commit(next, backup: false)
        return true
    }
    /// Logout closes this reader's in-memory journal. Protected account-bound files remain
    /// available only when that same account returns, matching Android's current behavior.
    func detach(owner expected: String) {
        if expected == owner { state = State(ownerTag: ""); owner = ""; failed = false }
    }
    /// Permanent deletion erases only that account's entries and drafts, even after the
    /// Firebase listener has already changed the current identity.
    func clear(owner expected: String? = nil) {
        let target = expected ?? owner
        guard !target.isEmpty else { return }
        if let url = file(target) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        if defaults.string(forKey: Self.migrationKey) == Self.tag(target) {
            if let legacyFile { try? FileManager.default.removeItem(at: legacyFile) }
            defaults.removeObject(forKey: Self.deletedKey)
        }
        if target == owner { state = State(ownerTag: ""); owner = ""; failed = false }
    }
    private func commit(_ next: State, backup shouldBackup: Bool = true) throws {
        guard owner == account(), next.ownerTag == Self.tag(owner) else { throw Failure.accountChanged }
        guard let url = file(owner) else { throw CocoaError(.fileNoSuchFile) }
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var flags = URLResourceValues(); flags.isExcludedFromBackup = true
        var mutableFolder = folder; try mutableFolder.setResourceValues(flags)
        var sorted = next; sorted.entries.sort { $0.date > $1.date }
        try writeData(JSONEncoder().encode(sorted), url)
        state = sorted
        if shouldBackup { backup(owner) }
    }
    nonisolated static func protectedWrite(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    // MARK: Android's format

    private struct Stored: Codable {
        let id: String
        let dateIso: String
        let content: String
        let moodName: String
        let astrologicalContext: String
    }

    /// java.time's ISO_DATE_TIME for a LocalDateTime: local wall-clock time, no zone.
    private static let isoLocal: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    private static func encode(_ list: [JournalEntry]) throws -> Data {
        try JSONEncoder().encode(list.map {
            Stored(id: $0.id, dateIso: isoLocal.string(from: $0.date), content: $0.content,
                   moodName: $0.mood.rawValue, astrologicalContext: $0.astrologicalContext)
        })
    }

    private static func decode(_ data: Data) throws -> [JournalEntry] {
        try JSONDecoder().decode([Stored].self, from: data).map {
            guard !$0.id.isEmpty, $0.id.utf16.count <= 1024, let date = parseDate($0.dateIso) else { throw CocoaError(.fileReadCorruptFile) }
            return JournalEntry(id: $0.id, date: date, content: $0.content,
                         mood: JournalMood(rawValue: $0.moodName) ?? .calm, astrologicalContext: $0.astrologicalContext)
        }
    }

    /// Android writes "2026-10-21T18:45:12.123456" (fractions vary); the seconds are enough.
    private static func parseDate(_ raw: String) -> Date? {
        guard raw.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?$"#, options: .regularExpression) != nil else { return nil }
        let trimmed = String(raw.prefix(19))
        return isoLocal.date(from: trimmed)
    }
}
