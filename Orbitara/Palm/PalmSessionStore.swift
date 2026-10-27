import CryptoKit
import Foundation

/// One short-lived, file-protected session per account. No image enters defaults or backups.
struct PalmSessionStorage {
    let directory: URL
    func load(uid: String) -> PalmSession? {
        guard let url = file(uid: uid), let data = try? Data(contentsOf: url) else { return nil }
        guard let value = try? JSONDecoder().decode(PalmSession.self, from: data), value.isUsable(owner: uid) else {
            clear(uid: uid)
            return nil
        }
        return value
    }
    @discardableResult func save(_ session: PalmSession) -> Bool {
        guard session.isUsable(owner: session.owner), let url = file(uid: session.owner) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var folder = url.deletingLastPathComponent()
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            #if os(iOS)
            let options: Data.WritingOptions = [.atomic, .completeFileProtection]
            #else
            // macOS command-line tests cannot create iOS Data Protection files. The iOS
            // target always takes the protected branch above; host tests exercise storage IO.
            let options: Data.WritingOptions = [.atomic]
            #endif
            try JSONEncoder().encode(session).write(to: url, options: options)
            return true
        } catch { return false }
    }
    func clear(uid: String) {
        if let url = file(uid: uid) { try? FileManager.default.removeItem(at: url) }
    }
    func pruneExpired() {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey]) else { return }
        for url in urls where url.pathExtension == "json" {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > 4_000_000 { try? FileManager.default.removeItem(at: url); continue }
            // Complete file protection may temporarily make a valid session unreadable.
            // A locked file is not proof of expiry or corruption.
            guard let data = try? Data(contentsOf: url) else { continue }
            guard let session = try? JSONDecoder().decode(PalmSession.self, from: data), session.isUsable(owner: session.owner) else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
        }
    }
    private func file(uid: String) -> URL? {
        guard !uid.isEmpty, uid != "local" else { return nil }
        let key = SHA256.hash(data: Data(uid.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(key + ".json")
    }
}


enum PalmSessionStore {
    private static var storage: PalmSessionStorage? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            .map { PalmSessionStorage(directory: $0.appendingPathComponent("PalmSessions", isDirectory: true)) }
    }
    static func load(uid: String) -> PalmSession? { storage?.load(uid: uid) }
    @discardableResult static func save(_ session: PalmSession) -> Bool { storage?.save(session) ?? false }
    static func clear(uid: String) { storage?.clear(uid: uid) }
    static func pruneExpired() { storage?.pruneExpired() }
}
