import CryptoKit
import Foundation

/// Only server-confirmed reports enter this account-scoped, file-protected archive.
nonisolated enum ReportArchive {
    struct Entry: Codable, Identifiable, Sendable {
        let id: String
        let uid: String
        let savedAt: Date
        let document: ReportDocument
    }

    static func key(facts: [String: Any], kind: ReportKind = .compatibility) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: facts, options: [.sortedKeys]) else { return nil }
        return digest(Data((kind.rawValue + "|1|").utf8) + data)
    }

    static func load(key: String, uid: String) -> Entry? {
        guard let url = file(key: key, uid: uid),
              let data = try? Data(contentsOf: url),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.uid == uid, entry.id == key, entry.document.isComplete else { return nil }
        return entry
    }

    static func list(uid: String) -> [Entry] {
        guard let folder = folder(uid: uid), let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "json" }.compactMap { load(key: $0.deletingPathExtension().lastPathComponent, uid: uid) }
            .sorted { $0.savedAt > $1.savedAt }
    }

    @discardableResult
    static func save(document: ReportDocument, key: String, uid: String) -> Bool {
        guard !uid.isEmpty, document.isComplete, let url = file(key: key, uid: uid) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var folder = url.deletingLastPathComponent()
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let entry = Entry(id: key, uid: uid, savedAt: .now, document: document)
            try JSONEncoder().encode(entry).write(to: url, options: [.atomic, .completeFileProtection])
            return true
        } catch { return false }
    }

    static func clear(uid: String) {
        if let folder = folder(uid: uid) { try? FileManager.default.removeItem(at: folder) }
        if let folder = exportFolder(uid: uid) { try? FileManager.default.removeItem(at: folder) }
    }

    static func remove(key: String, uid: String) {
        if let url = file(key: key, uid: uid) { try? FileManager.default.removeItem(at: url) }
    }

    static func exportFolder(uid: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ReportExports", isDirectory: true).appendingPathComponent(digest(Data(uid.utf8)), isDirectory: true)
    }

    private static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private static func folder(uid: String) -> URL? {
        guard !uid.isEmpty else { return nil }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Reports", isDirectory: true).appendingPathComponent(digest(Data(uid.utf8)), isDirectory: true)
    }
    private static func file(key: String, uid: String) -> URL? {
        guard key.count == 64, key.allSatisfy({ $0.isHexDigit }) else { return nil }
        return folder(uid: uid)?.appendingPathComponent(key + ".json")
    }
}
