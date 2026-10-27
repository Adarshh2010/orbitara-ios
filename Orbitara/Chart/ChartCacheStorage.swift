import CryptoKit
import Foundation

nonisolated struct ChartCacheStorage: Sendable {
    let directory: URL
    private struct Entry: Codable { let owner: String; let key: String; let snapshot: ChartSnapshot }
    static func digest(_ value: Data) -> String { SHA256.hash(data: value).map { String(format: "%02x", $0) }.joined() }
    func read(owner: String, key: String) throws -> ChartSnapshot? {
        let url = try file(owner: owner, key: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 4_000_000 else { throw CocoaError(.fileReadCorruptFile) }
        let bytes = try Data(contentsOf: url)
        guard let entry = try? JSONDecoder().decode(Entry.self, from: bytes), entry.owner == owner, entry.key == key else { throw CocoaError(.fileReadCorruptFile) }
        return entry.snapshot
    }
    func save(_ snapshot: ChartSnapshot, owner: String, key: String) throws {
        let url = try file(owner: owner, key: key)
        let bytes = try JSONEncoder().encode(Entry(owner: owner, key: key, snapshot: snapshot))
        guard bytes.count <= 4_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var folder = url.deletingLastPathComponent(), flags = URLResourceValues(); flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        #if os(iOS)
        try bytes.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try bytes.write(to: url, options: .atomic)
        #endif
    }
    func remove(owner: String, key: String) throws { let url = try file(owner: owner, key: key); if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }
    func clear(owner: String) throws {
        guard !owner.isEmpty else { return }
        let folder = directory.appendingPathComponent(Self.digest(Data(owner.utf8)), isDirectory: true)
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }
    private func file(owner: String, key: String) throws -> URL {
        guard !owner.isEmpty, key.count == 64, key.allSatisfy(\.isHexDigit) else { throw CocoaError(.fileNoSuchFile) }
        return directory.appendingPathComponent(Self.digest(Data(owner.utf8)), isDirectory: true).appendingPathComponent(key + ".json")
    }
}
