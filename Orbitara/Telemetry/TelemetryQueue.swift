import CryptoKit
import Foundation

nonisolated struct QueuedTelemetry: Codable, Equatable, Sendable {
    let id: UUID
    let event: OpsEvent
    let at: Int64
    var attempts: Int
}
nonisolated struct TelemetryQueue: Codable, Sendable {
    let owner: String
    var events: [QueuedTelemetry] = []
    var firstInsight = false
    var dailyDay: String?
    mutating func add(_ event: OpsEvent, now: Date) {
        events.append(QueuedTelemetry(id: UUID(), event: event, at: Int64(now.timeIntervalSince1970 * 1000), attempts: 0))
        events = Array(events.suffix(200))
    }
    mutating func settle(_ batch: [QueuedTelemetry], success: Bool) {
        let ids = Set(batch.map(\.id))
        if success { events.removeAll { ids.contains($0.id) } }
        else {
            for index in events.indices where ids.contains(events[index].id) { events[index].attempts += 1 }
            events.removeAll { $0.attempts >= 3 }
        }
    }
}

nonisolated struct TelemetryStorage: Sendable {
    let directory: URL
    static func fingerprint(_ text: String) -> String { SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined() }
    private func file(_ owner: String) -> URL { directory.appendingPathComponent(Self.fingerprint(owner) + ".json") }
    func read(_ owner: String) -> TelemetryQueue? {
        let url = file(owner)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 256_000,
              let bytes = try? Data(contentsOf: url), var queue = try? JSONDecoder().decode(TelemetryQueue.self, from: bytes), queue.owner == owner else { return nil }
        var ids = Set<UUID>()
        queue.events = Array(queue.events.filter { $0.at >= 0 && (0..<3).contains($0.attempts) && ids.insert($0.id).inserted }.suffix(200))
        return queue
    }
    func save(_ queue: TelemetryQueue) {
        guard !queue.owner.isEmpty, let bytes = try? JSONEncoder().encode(queue), bytes.count <= 256_000 else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var folder = directory, flags = URLResourceValues(); flags.isExcludedFromBackup = true
            try folder.setResourceValues(flags)
            #if os(iOS)
            try bytes.write(to: file(queue.owner), options: [.atomic, .completeFileProtection])
            #else
            try bytes.write(to: file(queue.owner), options: .atomic)
            #endif
        } catch { /* Reporting never changes a product action's result. */ }
    }
    func clear(_ owner: String) { try? FileManager.default.removeItem(at: file(owner)) }
    func clearAll() { try? FileManager.default.removeItem(at: directory) }
}

nonisolated struct TelemetryBatch: Encodable, Sendable {
    struct Event: Encodable, Sendable { let id: String; let name: String; let at: Int64; let props: [String: TelemetryValue] }
    let events: [Event]
    let context: [String: TelemetryValue]
    init(_ events: [QueuedTelemetry], context: [String: TelemetryValue]) {
        self.events = events.map { Event(id: $0.id.uuidString.lowercased(), name: $0.event.name.rawValue, at: $0.at, props: $0.event.props) }
        self.context = context
    }
}
