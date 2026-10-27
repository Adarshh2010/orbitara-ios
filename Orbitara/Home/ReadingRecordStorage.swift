import CryptoKit
import Foundation

/// Only dated words, file-protected and excluded from backups. One file per identity.
struct ReadingRecordStorage {
    let directory: URL
    private struct Envelope: Codable { let owner: String; let days: [KeptReading] }

    func load(uid: String) throws -> [KeptReading] {
        let file = try url(uid)
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 8_000_000 else { throw CocoaError(.fileReadCorruptFile) }
        let saved = try JSONDecoder().decode(Envelope.self, from: Data(contentsOf: file))
        guard saved.owner == uid, saved.days.count <= 120,
              saved.days.allSatisfy({ ReadingDates.date($0.dateKey) != nil }) else { throw CocoaError(.fileReadCorruptFile) }
        return saved.days
    }

    func save(_ days: [KeptReading], uid: String) throws {
        guard days.count <= 120, days.allSatisfy({ ReadingDates.date($0.dateKey) != nil }) else { throw CocoaError(.fileWriteUnknown) }
        let file = try url(uid)
        let data = try JSONEncoder().encode(Envelope(owner: uid, days: days))
        guard data.count <= 8_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
    }

    func clear(uid: String) throws {
        let file = try url(uid)
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    private func url(_ uid: String) throws -> URL {
        guard !uid.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let name = SHA256.hash(data: Data(uid.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name + ".json")
    }
}
