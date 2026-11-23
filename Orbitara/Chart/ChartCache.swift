import Foundation
import Observation

/// Concurrent readers share a worker. Every publication/write is still owned by its UID epoch.
@MainActor @Observable final class ChartCache {
    private struct Flight { let ticket: UUID; let work: Task<WorkerResult, Never> }
    private struct WorkerResult: Sendable { let chart: ChartSnapshot?; let cached: Bool; let invalid: Bool }
    private var memory: [String: ChartSnapshot] = [:]
    @ObservationIgnored private var flights: [String: Flight] = [:]
    @ObservationIgnored private var epochs: [String: UUID] = [:]
    private let account: () -> String
    private let storage: ChartCacheStorage
    private let key: @Sendable (ChartBirthInput) -> String?
    private let validate: @Sendable (ChartBirthInput, ChartSnapshot) -> Bool
    private let calculate: @Sendable (ChartBirthInput) async -> ChartSnapshot?
    init(account: @escaping () -> String, storage: ChartCacheStorage, key: @escaping @Sendable (ChartBirthInput) -> String?,
         validate: @escaping @Sendable (ChartBirthInput, ChartSnapshot) -> Bool,
         calculate: @escaping @Sendable (ChartBirthInput) async -> ChartSnapshot?) {
        self.account = account; self.storage = storage; self.key = key; self.validate = validate; self.calculate = calculate
    }
    /// A synchronous lookup for views. Reading this observes newly published chart results.
    func current(_ input: ChartBirthInput, owner: String) -> ChartSnapshot? {
        guard owner == account(), let fingerprint = key(input) else { return nil }
        return memory[ChartCacheStorage.digest(Data(owner.utf8)) + "|" + fingerprint]
    }
    func load(_ input: ChartBirthInput, owner: String) async -> ChartSnapshot? {
        guard owner == account(), !Task.isCancelled else { return nil }
        let epoch = epochs[owner] ?? UUID(); epochs[owner] = epoch
        guard let fingerprint = key(input) else {
            let result = await calculate(input)
            return owner == account() && epochs[owner] == epoch && !Task.isCancelled ? result : nil
        }
        let slot = ChartCacheStorage.digest(Data(owner.utf8)) + "|" + fingerprint
        if let chart = memory[slot] { return chart }
        let flight: Flight
        if let existing = flights[slot] { flight = existing }
        else {
            let storage = storage, validate = validate, calculate = calculate
            let work = Task.detached(priority: .userInitiated) {
                var invalid = false
                do {
                    if let chart = try storage.read(owner: owner, key: fingerprint) {
                        if validate(input, chart) { return WorkerResult(chart: chart, cached: true, invalid: false) }
                        invalid = true
                    }
                } catch { invalid = (error as? CocoaError)?.code == .fileReadCorruptFile }
                guard !Task.isCancelled else { return WorkerResult(chart: nil, cached: false, invalid: invalid) }
                let chart = await calculate(input)
                return WorkerResult(chart: chart.flatMap { validate(input, $0) ? $0 : nil }, cached: false, invalid: invalid)
            }
            flight = Flight(ticket: UUID(), work: work); flights[slot] = flight
        }
        let result = await flight.work.value
        if flights[slot]?.ticket == flight.ticket { flights.removeValue(forKey: slot) }
        guard owner == account(), epochs[owner] == epoch, !Task.isCancelled else { return nil }
        guard let chart = result.chart else { if result.invalid { try? storage.remove(owner: owner, key: fingerprint) }; return nil }
        memory[slot] = chart
        if !result.cached { try? storage.save(chart, owner: owner, key: fingerprint) }
        return chart
    }
    func clear(owner: String) {
        epochs[owner] = UUID()
        let prefix = ChartCacheStorage.digest(Data(owner.utf8)) + "|"
        for slot in Array(flights.keys).filter({ $0.hasPrefix(prefix) }) { flights.removeValue(forKey: slot)?.work.cancel() }
        for slot in Array(memory.keys).filter({ $0.hasPrefix(prefix) }) { memory.removeValue(forKey: slot) }
        try? storage.clear(owner: owner)
    }
}
