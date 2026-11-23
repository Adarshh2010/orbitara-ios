import CryptoKit
import Foundation

@MainActor struct LibraryProgressStorage: LibraryProgressPersistence {
    let directory: URL
    private struct Envelope: Codable { let schema: Int; let owner: String; let value: LibraryProgressSnapshot }

    func load(owner: String) throws -> LibraryProgressSnapshot {
        let file = try url(owner)
        guard FileManager.default.fileExists(atPath: file.path) else { return .init() }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 2_000_000 else { throw CocoaError(.fileReadCorruptFile) }
        let saved = try JSONDecoder().decode(Envelope.self, from: Data(contentsOf: file))
        guard saved.schema == 1, saved.owner == owner, valid(saved.value) else { throw CocoaError(.fileReadCorruptFile) }
        return saved.value
    }
    func save(_ value: LibraryProgressSnapshot, owner: String) throws {
        guard valid(value) else { throw CocoaError(.fileWriteUnknown) }
        let data = try JSONEncoder().encode(Envelope(schema: 1, owner: owner, value: value))
        guard data.count <= 2_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        let file = try url(owner)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory, attributes = URLResourceValues(); attributes.isExcludedFromBackup = true
        try folder.setResourceValues(attributes)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
    }
    func clear(owner: String) throws {
        let file = try url(owner)
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
    private func url(_ owner: String) throws -> URL {
        guard !owner.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let digest = SHA256.hash(data: Data(owner.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
    private func valid(_ value: LibraryProgressSnapshot) -> Bool {
        func id(_ value: String) -> Bool {
            !value.isEmpty && value.utf8.count <= 128 && value.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95 }
        }
        return value.saved.count <= 5000 && value.completed.count <= 5000 && value.opened.count <= 5000 &&
            value.saved.allSatisfy(id) && value.completed.allSatisfy(id) && value.opened.allSatisfy { id($0.key) && (-719162...2932896).contains($0.value) } &&
            (value.lastOpened.map(id) ?? true) &&
            (value.openOrder.map { $0.count <= 5000 && $0.allSatisfy(id) } ?? true)
    }
}
