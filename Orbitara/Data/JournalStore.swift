import Foundation
import Observation

/// How the reader felt, as words (Android: CosmicMood, same names and labels).
enum JournalMood: String, Codable, CaseIterable {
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
struct JournalEntry: Identifiable, Equatable {
    var id = UUID().uuidString.lowercased()
    var date = Date()
    var content: String
    var mood: JournalMood
    /// The question the entry answers, or the reading's context.
    var astrologicalContext: String

    var isSavedReading: Bool { id.hasPrefix("ask:") }
}

/// The journal on this phone (Android: data/JournalManager.kt). The reader's own words, so it is
/// kept in a file iOS encrypts while the phone is locked, in the same JSON Android writes, which
/// lets the cloud backup carry it between an Android phone and an iPhone.
@Observable
final class JournalStore {
    static let shared = JournalStore()

    private(set) var entries: [JournalEntry] = []
    /// True when the file exists but could not be read; the words are never thrown away for it.
    private(set) var loadFailed = false

    @ObservationIgnored private var deletedIds: Set<String> = []
    private static let deletedKey = "orbitara.journal.deletedIds"

    private init() {
        deletedIds = Set(UserDefaults.standard.stringArray(forKey: Self.deletedKey) ?? [])
        reload()
    }

    func reload() {
        guard let url = Self.fileURL, FileManager.default.fileExists(atPath: url.path) else {
            entries = []
            loadFailed = false
            return
        }
        do {
            entries = try Self.decode(Data(contentsOf: url)).sorted { $0.date > $1.date }
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    /// Adds or replaces [entry], newest first, and backs the journal up.
    func save(_ entry: JournalEntry) throws {
        let previous = deletedIds
        deletedIds.remove(entry.id)
        do { try write([entry] + entries.filter { $0.id != entry.id }) }
        catch { deletedIds = previous; throw error }
    }

    func delete(_ id: String) throws {
        let previous = deletedIds
        deletedIds.insert(id)
        do { try write(entries.filter { $0.id != id }) }
        catch { deletedIds = previous; throw error }
    }

    /// The journal for the cloud backup, at most [maxBytes] of UTF-8: the oldest entries drop off
    /// first, so one long journal never fails the whole backup. Nil when there is nothing.
    func exportJSON(maxBytes: Int) -> String? {
        guard !loadFailed, !entries.isEmpty else { return nil }
        var kept = entries.sorted { $0.date > $1.date }
        while !kept.isEmpty {
            if let data = try? Self.encode(kept), data.count <= maxBytes { return String(data: data, encoding: .utf8) }
            kept.removeLast()
        }
        return nil
    }

    /// Merges a restored journal with this phone's, keeping local edits and never bringing back
    /// an entry deleted here.
    func mergeRestored(_ json: String) {
        guard !loadFailed, let restored = try? Self.decode(Data(json.utf8)) else { return }
        let local = Set(entries.map(\.id))
        let added = restored.filter { !local.contains($0.id) && !deletedIds.contains($0.id) }
        guard !added.isEmpty else { return }
        try? write(entries + added, backup: false)
    }

    /// Signing out: the next account must never see these words.
    func clear() {
        if let url = Self.fileURL { try? FileManager.default.removeItem(at: url) }
        UserDefaults.standard.removeObject(forKey: Self.deletedKey)
        deletedIds = []
        entries = []
        loadFailed = false
    }

    private func write(_ list: [JournalEntry], backup: Bool = true) throws {
        guard !loadFailed else { throw CocoaError(.fileReadCorruptFile) }
        guard let url = Self.fileURL else { throw CocoaError(.fileNoSuchFile) }
        let sorted = list.sorted { $0.date > $1.date }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encode(sorted).write(to: url, options: [.atomic, .completeFileProtection])
        UserDefaults.standard.set(Array(deletedIds), forKey: Self.deletedKey)
        entries = sorted
        if backup, let profile = ProfileStore.shared.profile {
            Task { await CloudBackup.sync(profile) }
        }
    }

    // MARK: Android's format

    private struct Stored: Codable {
        let id: String
        let dateIso: String
        let content: String
        let moodName: String
        let astrologicalContext: String
    }

    private static let fileURL: URL? = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appending(path: "Journal/journal.json")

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
            JournalEntry(id: $0.id, date: parseDate($0.dateIso), content: $0.content,
                         mood: JournalMood(rawValue: $0.moodName) ?? .calm, astrologicalContext: $0.astrologicalContext)
        }
    }

    /// Android writes "2026-10-21T18:45:12.123456" (fractions vary); the seconds are enough.
    private static func parseDate(_ raw: String) -> Date {
        let trimmed = String(raw.prefix(19))
        return isoLocal.date(from: trimmed) ?? .now
    }
}
