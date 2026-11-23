import Foundation

@MainActor protocol DailyLoopOwnedPersistence {
    func read(owner: String) throws -> Data?
    func write(_ data: Data, owner: String) throws
    func remove(owner: String) throws
}
nonisolated struct DailyLoopSignalLease: Equatable, Sendable {
    let session: ProfileSessionLease
    /// Rotates when notification consent/preferences change, even if the UID returns unchanged.
    let consent: UUID
    let allowsQuestions: Bool
    var owner: String { session.owner }
}

/// All recording requires an explicit current consent/session lease and protected data access.
/// Constructing the store or returning nil from current() records nothing and reads no files.
@MainActor final class DailyLoopSignalsStore {
    enum Status { case inactive, ready, unavailable, resetRequired }
    private(set) var status = Status.inactive
    private(set) var revision = UUID()
    private let storage: any DailyLoopOwnedPersistence
    private let current: () -> DailyLoopSignalLease?
    private let available: () -> Bool
    private let now: () -> Date
    private let zone: () -> TimeZone
    private var cache: DailyLoopSignalRecord?
    private var cachedLease: DailyLoopSignalLease?
    private var busy = false
    private var generation = UUID()
    private var removals = Set<String>()

    init(storage: any DailyLoopOwnedPersistence, current: @escaping () -> DailyLoopSignalLease?,
         available: @escaping () -> Bool, now: @escaping () -> Date = Date.init,
         zone: @escaping () -> TimeZone = { .current }) {
        self.storage = storage; self.current = current; self.available = available; self.now = now; self.zone = zone
    }
    private func authorized(_ lease: DailyLoopSignalLease) -> Bool {
        guard current() == lease, available(), !lease.owner.isEmpty else { status = .inactive; return false }
        guard !removals.contains(lease.owner) else { status = .resetRequired; return false }
        return true
    }
    private func load(_ lease: DailyLoopSignalLease, at date: Date) -> DailyLoopSignalRecord? {
        guard authorized(lease), DailyLoopSignalRecord.validDate(date) else { return nil }
        let epoch = generation
        if cachedLease == lease, let cache {
            guard cache.valid(owner: lease.owner, now: date) else { status = .unavailable; return nil }
            return cache
        }
        do {
            let record: DailyLoopSignalRecord
            if let data = try storage.read(owner: lease.owner) {
                guard data.count <= 65_536, Self.knownSchema(data),
                      let decoded = try? JSONDecoder().decode(DailyLoopSignalRecord.self, from: data),
                      decoded.valid(owner: lease.owner, now: date) else { status = .unavailable; return nil }
                record = decoded
            } else { record = DailyLoopSignalRecord(owner: lease.owner, now: date) }
            guard epoch == generation, authorized(lease) else { return nil }
            cachedLease = lease; cache = record; revision = UUID(); status = .ready
            return record
        } catch { status = .unavailable; return nil }
    }
    func snapshot(expected lease: DailyLoopSignalLease) -> DailyLoopSignalRecord? {
        guard !busy else { return nil }
        let date = now()
        guard let record = load(lease, at: date) else { return nil }
        var pruned = record; pruned.prune(now: date, allowsQuestions: lease.allowsQuestions)
        if pruned != record {
            guard transact(lease, { value, _ in value = pruned; return true }) else { return nil }
        }
        return authorized(lease) ? cache : nil
    }
    @discardableResult private func transact(_ lease: DailyLoopSignalLease,
        _ change: (inout DailyLoopSignalRecord, Date) -> Bool) -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false; finishRemovals() }
        let epoch = generation, date = now()
        guard var value = load(lease, at: date) else { return false }
        value.prune(now: date, allowsQuestions: lease.allowsQuestions)
        guard change(&value, date) else { return false }
        value.updatedAt = max(value.updatedAt, date)
        guard value.valid(owner: lease.owner, now: date), authorized(lease), epoch == generation,
              let data = try? JSONEncoder().encode(value), data.count <= 65_536 else { return false }
        do { try storage.write(data, owner: lease.owner) }
        catch { cache = nil; cachedLease = nil; revision = UUID(); status = .unavailable; return false }
        guard epoch == generation, authorized(lease) else {
            cache = nil; cachedLease = nil; revision = UUID()
            return false
        }
        cache = value; cachedLease = lease; revision = UUID(); status = .ready
        return true
    }
    @discardableResult func recordOpen(expected lease: DailyLoopSignalLease) -> Bool {
        transact(lease) { value, date in
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone()
            if value.hours.reduce(0,+) > 400 { value.hours = value.hours.map { $0 / 2 } }
            value.hours[calendar.component(.hour, from: date)] += 1; value.lastOpen = date
            value.activeDays = Array(Set(value.activeDays + [Self.day(date, zone: zone())]).sorted(by: >).prefix(21))
            return true
        }
    }
    @discardableResult func recordQuestion(_ text: String, category: String, expected lease: DailyLoopSignalLease) -> Bool {
        guard lease.allowsQuestions else { return false }
        let clean = DailyLoopSignalRecord.clean(text, limit: 240)
        guard clean.utf16.count >= 6 else { return false }
        return transact(lease) { value, date in
            value.questions.removeAll { $0.text == clean }
            value.questions.insert(.init(text: clean, category: DailyLoopSignalRecord.clean(category, limit: 40), at: date), at: 0)
            value.questions = Array(value.questions.prefix(6)); value.openQuestion = nil
            return true
        }
    }
    @discardableResult func setFollowUp(_ text: String?, expected lease: DailyLoopSignalLease) -> Bool {
        guard lease.allowsQuestions else { return false }
        return transact(lease) { value, date in
            let clean = text.map { DailyLoopSignalRecord.clean($0, limit: 160) } ?? ""
            value.openQuestion = clean.isEmpty ? nil : .init(text: clean, category: "", at: date)
            return true
        }
    }
    @discardableResult func recordSent(id: String, beat: DailyLoopPolicy.Beat, deliveredAt: Date? = nil,
                                       expected lease: DailyLoopSignalLease) -> Bool {
        guard DailyLoopSignalRecord.validReceipt(id) else { return false }
        return transact(lease) { value, date in
            let delivery = deliveredAt ?? date
            guard DailyLoopSignalRecord.validDate(delivery), delivery <= date,
                  date.timeIntervalSince(delivery) <= 30 * 86_400,
                  !value.receipts.contains(where: { $0.id == id }) else { return false }
            var stats = value.engagement[beat.rawValue] ?? .init()
            if stats.sent >= 1_000_000 { stats.sent /= 2; stats.opened /= 2 }
            stats.sent += 1; value.engagement[beat.rawValue] = stats
            value.receipts.append(.init(id: id, beat: beat, at: delivery))
            value.receipts.sort { $0.at < $1.at }
            value.receipts = Array(value.receipts.suffix(128))
            let day = Self.day(delivery, zone: zone())
            if let previous = value.previousDay, day < previous { return true }
            if value.previousDay != day { value.previousDay = day; value.previousBeats = [] }
            if !value.previousBeats.contains(beat), value.previousBeats.count < 3 { value.previousBeats.append(beat) }
            return true
        }
    }
    @discardableResult func recordOpened(id: String, expected lease: DailyLoopSignalLease) -> Bool {
        transact(lease) { value, _ in
            guard let index = value.receipts.firstIndex(where: { $0.id == id }), !value.receipts[index].opened else { return false }
            value.receipts[index].opened = true
            let key = value.receipts[index].beat.rawValue
            guard var stats = value.engagement[key], stats.opened < stats.sent else { return false }
            stats.opened += 1; value.engagement[key] = stats
            return true
        }
    }
    @discardableResult func selectVariant(beat: DailyLoopPolicy.Beat, count: Int, expected lease: DailyLoopSignalLease) -> Int? {
        guard (1...10_000).contains(count) else { return nil }
        var result: Int?
        let saved = transact(lease) { value, _ in
            let next = value.variants[beat.rawValue].map { ($0 + 1) % count } ?? 0
            value.variants[beat.rawValue] = next; result = next; return true
        }
        return saved ? result : nil
    }
    /// Caller must persist its disabled/reset-required preference before cleanup. Failed cleanup
    /// remains blocked in this process and is retried explicitly; it is never reported as erased.
    @discardableResult func clear(owner: String) -> Bool {
        guard !owner.isEmpty else { return false }
        generation = UUID(); cache = nil; cachedLease = nil; revision = UUID(); removals.insert(owner)
        if busy { status = .resetRequired; return false }
        finishRemovals()
        return !removals.contains(owner)
    }
    private func finishRemovals() {
        for owner in Array(removals) {
            do { try storage.remove(owner: owner); removals.remove(owner) }
            catch { status = .resetRequired }
        }
        if removals.isEmpty, cache == nil { status = .inactive }
    }
    private static func day(_ date: Date, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let c = calendar.dateComponents([.year,.month,.day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    private static func knownSchema(_ data: Data) -> Bool {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
        let keys = Set(["schema","owner","updatedAt","lastOpen","hours","activeDays","questions","openQuestion","engagement","receipts","variants","previousDay","previousBeats"])
        guard Set(root.keys).isSubset(of: keys) else { return false }
        func known(_ value: Any, _ allowed: Set<String>) -> Bool {
            guard let object = value as? [String: Any] else { return false }
            return Set(object.keys).isSubset(of: allowed)
        }
        if let questions = root["questions"] as? [Any], !questions.allSatisfy({ known($0, ["text","category","at"]) }) { return false }
        if let question = root["openQuestion"], !known(question, ["text","category","at"]) { return false }
        if let receipts = root["receipts"] as? [Any], !receipts.allSatisfy({ known($0, ["id","beat","at","opened"]) }) { return false }
        if let values = root["engagement"] as? [String: Any], !values.values.allSatisfy({ known($0, ["sent","opened"]) }) { return false }
        return true
    }
}
