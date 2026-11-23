import CryptoKit
import Foundation

nonisolated struct DailyLoopDeliveryLimit {
    let calendar: Calendar
    let cap: Int

    func allows(_ fire: Date, occupied: some Sequence<Date>) -> Bool {
        var count = 0
        let morning = calendar.component(.hour, from: fire) < 12
        for date in occupied {
            if abs(date.timeIntervalSince(fire)) < 5400 { return false }
            if calendar.isDate(date, inSameDayAs: fire) {
                count += 1
                if morning && calendar.component(.hour, from: date) < 12 { return false }
            }
        }
        return count < cap
    }
}

/// A device-wide budget for local reminders. Only hashed request IDs and times are stored.
/// A slot that might already have fired still counts if its notification was cleared.
@MainActor final class DailyLoopDeliveryLedger {
    private struct Entry: Codable {
        let fire: Date
        var cancelling = false
    }

    private struct Record: Codable {
        var schema = 1
        var entries: [String: Entry] = [:]
    }

    private let storage: any DailyLoopOwnedPersistence
    private let available: () -> Bool
    private let clock: () -> Date
    private let key = "device"

    init(storage: any DailyLoopOwnedPersistence, available: @escaping () -> Bool, clock: @escaping () -> Date = Date.init) {
        self.storage = storage
        self.available = available
        self.clock = clock
    }

    /// Nil means the budget is unavailable, so the personalized scheduler cannot add requests.
    func reservations() -> [String: Date]? {
        load(at: clock())?.entries.mapValues(\.fire)
    }

    func awaitingCancellation() -> Set<String> {
        guard let record = load(at: clock()) else { return [] }
        return Set(record.entries.filter { $0.value.cancelling }.keys)
    }

    func reserve(id: String, fire: Date, limit: DailyLoopDeliveryLimit? = nil,
                 observed: [String: Date] = [:]) -> Bool {
        let now = clock()
        let fingerprint = Self.fingerprint(id)
        guard DailyLoopSignalRecord.validReceipt(id), DailyLoopSignalRecord.validDate(fire), fire > now,
              var record = load(at: now), record.entries.count < 96, record.entries[fingerprint] == nil else { return false }
        if let limit {
            let occupied = record.entries.mapValues(\.fire).merging(observed) { _, delivery in delivery }
            guard limit.allows(fire, occupied: occupied.values) else { return false }
        }
        record.entries[fingerprint] = Entry(fire: fire)
        return save(record)
    }

    /// An observed campaign uses a slot even if the reader later clears it. Its ID is hashed
    /// before it reaches this store and its content is never copied.
    @discardableResult func observe(_ deliveries: [String: Date]) -> Bool {
        let now = clock()
        guard !deliveries.isEmpty, var record = load(at: now) else { return false }
        let originalCount = record.entries.count
        for (id, date) in deliveries.sorted(by: { $0.value > $1.value }) {
            guard record.entries.count < 96 else { break }
            let fingerprint = Self.fingerprint(id)
            guard DailyLoopSignalRecord.validReceipt(id), DailyLoopSignalRecord.validDate(date), date <= now,
                  now.timeIntervalSince(date) <= 48 * 3600, record.entries[fingerprint] == nil else { continue }
            record.entries[fingerprint] = Entry(fire: date)
        }
        return record.entries.count != originalCount && save(record)
    }

    func cancel(_ ids: Set<String>, except adding: Set<String>) {
        let fingerprints = Set(ids.map(Self.fingerprint))
        markCancelling(except: adding) { fingerprints.contains($0) }
    }

    func cancelAll(except adding: Set<String>) {
        markCancelling(except: adding) { _ in true }
    }

    private func markCancelling(except adding: Set<String>, matching: (String) -> Bool) {
        let now = clock()
        guard var record = load(at: now) else { return }
        let adding = Set(adding.map(Self.fingerprint))
        var changed = false
        for (id, entry) in record.entries where entry.fire > now && !entry.cancelling && !adding.contains(id) && matching(id) {
            record.entries[id]?.cancelling = true
            changed = true
        }
        if changed { _ = save(record) }
    }

    /// A cancellation request is asynchronous. Free the slot only when a later pending-list
    /// read confirms absence and the trigger is safely in the future.
    func confirmCancellations(_ requested: Set<String>, pending: Set<String>) {
        guard !requested.isEmpty else { return }
        let now = clock()
        guard var record = load(at: now) else { return }
        let pending = Set(pending.map(Self.fingerprint))
        let count = record.entries.count
        record.entries = record.entries.filter { id, entry in
            !requested.contains(id) || !entry.cancelling || pending.contains(id) || entry.fire.timeIntervalSince(now) <= 120
        }
        if record.entries.count != count { _ = save(record) }
    }

    private func load(at now: Date) -> Record? {
        guard available(), DailyLoopSignalRecord.validDate(now) else { return nil }
        do {
            guard let data = try storage.read(owner: key) else { return Record() }
            guard data.count <= 16_384, var record = try? JSONDecoder().decode(Record.self, from: data),
                  record.schema == 1, record.entries.count <= 96,
                  record.entries.allSatisfy({ $0.key.utf8.count == 64 && $0.key.utf8.allSatisfy(Self.isLowerHex) &&
                      DailyLoopSignalRecord.validDate($0.value.fire) }) else { return nil }
            record.entries = record.entries.filter { now.timeIntervalSince($0.value.fire) <= 48 * 3600 }
            return record
        } catch { return nil }
    }

    private func save(_ record: Record) -> Bool {
        guard available(), let data = try? JSONEncoder().encode(record), data.count <= 16_384 else { return false }
        do { try storage.write(data, owner: key); return true }
        catch { return false }
    }

    nonisolated static func fingerprint(_ id: String) -> String {
        SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func isLowerHex(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (97...102).contains(byte)
    }
}
