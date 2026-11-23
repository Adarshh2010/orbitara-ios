import CryptoKit
import Foundation

@MainActor struct QuestionCheckoutStorage: QuestionCheckoutPersistence {
    let directory: URL
    func read(owner: String) throws -> Data? {
        let file = try url(owner)
        do {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 1_048_576 else { throw CocoaError(.fileReadCorruptFile) }
            return try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }
    func write(_ data: Data, owner: String) throws {
        let file = try url(owner)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
    }
    func remove(owner: String) throws {
        let file = try url(owner)
        do { try FileManager.default.removeItem(at: file) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
    }
    private func url(_ owner: String) throws -> URL {
        guard !owner.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let digest = SHA256.hash(data: Data(owner.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
}
