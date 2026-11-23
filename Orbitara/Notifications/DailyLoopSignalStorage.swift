import CryptoKit
import Foundation

@MainActor struct DailyLoopSignalStorage: DailyLoopOwnedPersistence {
    let directory: URL
    func read(owner: String) throws -> Data? {
        let file = try url(owner)
        do {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 65_536 else { throw CocoaError(.fileReadCorruptFile) }
            return try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }
    func write(_ data: Data, owner: String) throws {
        guard data.count <= 65_536 else { throw CocoaError(.fileWriteOutOfSpace) }
        let file = try url(owner)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
        var marked = file
        try marked.setResourceValues(values)
    }
    func remove(owner: String) throws {
        do { try FileManager.default.removeItem(at: url(owner)) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
    }
    private func url(_ owner: String) throws -> URL {
        guard !owner.isEmpty, owner.utf8.count <= 256 else { throw CocoaError(.fileReadInvalidFileName) }
        let digest = SHA256.hash(data: Data(("Orbitara notification signals v1|" + owner).utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
}
