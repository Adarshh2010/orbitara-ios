import Foundation

@MainActor struct PublishedLibraryCache: PublishedLibraryPersistence {
    let file: URL
    func load() throws -> PublishedLibrarySnapshot? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        guard (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 2_000_000 else { throw CocoaError(.fileReadCorruptFile) }
        let value = try JSONDecoder().decode(PublishedLibrarySnapshot.self, from: Data(contentsOf: file))
        guard value.raw.utf8.count <= 1_048_576, value.fetchedAt.timeIntervalSince1970.isFinite else { throw CocoaError(.fileReadCorruptFile) }
        return value
    }
    func save(_ snapshot: PublishedLibrarySnapshot) throws {
        guard snapshot.raw.utf8.count <= 1_048_576, snapshot.fetchedAt.timeIntervalSince1970.isFinite else { throw CocoaError(.fileWriteUnknown) }
        let data = try JSONEncoder().encode(snapshot)
        guard data.count <= 2_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}
