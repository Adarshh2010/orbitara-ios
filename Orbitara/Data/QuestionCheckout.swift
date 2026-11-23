import Foundation
import Observation

@MainActor protocol QuestionCheckoutPersistence {
    func read(owner: String) throws -> Data?
    func write(_ data: Data, owner: String) throws
    func remove(owner: String) throws
}

/// Owns the crash/retry boundary. New checkouts need both a verified pack transaction and
/// the expected server balance; the client never grants questions itself.
@MainActor @Observable final class QuestionCheckout {
    nonisolated struct Receipt: Codable, Equatable, Sendable {
        let id: UUID
        let uid: String
        let product: QuestionPack
        let previousBalance: Int
        let previousTransactions: Set<String>
        /// The old app wrote recovery only after a successful store callback.
        let legacyCompleted: Bool
        var questions: Int { product.questions }
    }
    nonisolated struct Snapshot: Sendable {
        let balance: Int
        /// Verified RevenueCat non-subscription transactions for this exact question product.
        let transactions: Set<String>
        var purchaseConfirmed: Bool? = nil
    }
    nonisolated enum Status: Equatable, Sendable { case notLoaded, ready, pending(Receipt), unreadable }
    nonisolated enum Outcome: Equatable, Sendable { case delivered, pending, cancelled, failure(String) }
    nonisolated enum StoreResult: Equatable { case paid, cancelled, rejected(String) }
    private enum Phase: String, Codable { case ready, pending }
    private struct Record: Codable { let schema: Int; let owner: String; let phase: Phase; let pending: Receipt? }
    private struct Legacy: Decodable { let uid: String; let previousBalance: Int; let questions: Int }
    private var states: [String: Status] = [:]
    private var running = false
    private let storage: any QuestionCheckoutPersistence
    private let legacy: (String) -> Data?

    init(storage: any QuestionCheckoutPersistence, legacy: @escaping (String) -> Data? = { _ in nil }) {
        self.storage = storage; self.legacy = legacy
    }
    func status(owner: String) -> Status { states[owner] ?? .notLoaded }
    func needsCheck(owner: String) -> Bool { status(owner: owner) != .ready }
    func receipt(owner: String) -> Receipt? {
        if case .pending(let value) = status(owner: owner) { return value }; return nil
    }
    func reload(owner: String) {
        do {
            guard !owner.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            if let data = try storage.read(owner: owner) {
                guard data.count <= 1_048_576 else { throw CocoaError(.fileReadCorruptFile) }
                let record = try JSONDecoder().decode(Record.self, from: data)
                guard record.schema == 1, record.owner == owner,
                      (record.phase == .pending) == (record.pending != nil),
                      record.pending.map({ valid($0, owner: owner) }) ?? true else { throw CocoaError(.fileReadCorruptFile) }
                states[owner] = record.pending.map(Status.pending) ?? .ready
            } else if let data = legacy(owner) {
                guard data.count <= 1_048_576 else { throw CocoaError(.fileReadCorruptFile) }
                let old = try JSONDecoder().decode(Legacy.self, from: data)
                guard old.uid == owner, let product = QuestionPack.allCases.first(where: { $0.questions == old.questions }) else { throw CocoaError(.fileReadCorruptFile) }
                let receipt = Receipt(id: UUID(), uid: owner, product: product, previousBalance: old.previousBalance,
                                      previousTransactions: [], legacyCompleted: true)
                guard valid(receipt, owner: owner) else { throw CocoaError(.fileReadCorruptFile) }
                try save(receipt, owner: owner)
            } else { states[owner] = .ready }
        } catch { states[owner] = .unreadable }
    }

    func purchase(owner: String, product: QuestionPack, isCurrent: () -> Bool,
                  balance: () async -> Snapshot?, open: () async throws -> StoreResult,
                  reconcile: () async -> Snapshot?) async -> Outcome {
        guard !running else { return .failure("A checkout is already open.") }
        guard !Task.isCancelled, isCurrent() else { return .failure("Your account changed. Reopen the question store.") }
        reload(owner: owner)
        guard status(owner: owner) == .ready else { return .pending }
        running = true; defer { running = false }
        guard let before = await balance(), !Task.isCancelled, isCurrent() else {
            return .failure("Couldn't check your balance. Please try again when you're online.")
        }
        let receipt = Receipt(id: UUID(), uid: owner, product: product, previousBalance: before.balance,
                              previousTransactions: before.transactions, legacyCompleted: false)
        guard valid(receipt, owner: owner) else { return .failure("Couldn't check your balance. Please try again.") }
        do { try save(receipt, owner: owner) }
        catch { return .failure("Couldn't save checkout recovery on this iPhone. Check available storage and try again.") }
        // No store call has occurred yet, so a canceled preflight can safely release its marker.
        guard !Task.isCancelled, isCurrent() else { return cancel(receipt) ? .cancelled : .pending }
        do {
            switch try await open() {
            case .cancelled: return cancel(receipt) ? .cancelled : .pending
            case .rejected(let message): return cancel(receipt) ? .failure(message) : .pending
            case .paid: break
            }
            guard !Task.isCancelled, isCurrent() else { return .pending }
            let confirmed = await reconcile()
            guard !Task.isCancelled, isCurrent() else { return .pending }
            return settle(receipt, balance: confirmed) ? .delivered : .pending
        } catch {
            // Store/network errors can be ambiguous. Keep the pre-checkout marker across restart.
            return .pending
        }
    }

    func check(owner: String, isCurrent: () -> Bool, reconcile: () async -> Snapshot?) async -> Bool {
        guard !running, !Task.isCancelled, isCurrent() else { return false }
        reload(owner: owner)
        guard status(owner: owner) != .unreadable else { return false }
        let pending = receipt(owner: owner)
        let balance = await reconcile()
        guard !Task.isCancelled, isCurrent(), balance != nil else { return false }
        if let pending { return settle(pending, balance: balance) }
        return status(owner: owner) == .ready
    }

    func eraseAccount(owner: String) {
        try? storage.remove(owner: owner)
        states[owner] = .ready
    }
    private func valid(_ receipt: Receipt, owner: String) -> Bool {
        receipt.uid == owner && receipt.previousBalance >= 0 && receipt.previousBalance <= Int.max - receipt.questions &&
            validTransactions(receipt.previousTransactions)
    }
    private func settle(_ pending: Receipt, balance: Snapshot?) -> Bool {
        guard receipt(owner: pending.uid) == pending, let balance, validTransactions(balance.transactions) else { return false }
        let increased = balance.balance >= pending.previousBalance + pending.questions
        if pending.legacyCompleted { return increased && cancel(pending) }
        guard !balance.transactions.subtracting(pending.previousTransactions).isEmpty else { return false }
        return (balance.purchaseConfirmed ?? increased) && cancel(pending)
    }
    private func validTransactions(_ ids: Set<String>) -> Bool {
        ids.count <= 4096 && ids.allSatisfy { !$0.isEmpty && $0.utf8.count <= 256 }
    }
    private func cancel(_ pending: Receipt) -> Bool {
        guard receipt(owner: pending.uid) == pending else { return false }
        do { try save(nil, owner: pending.uid); return true } catch { return false }
    }
    private func save(_ pending: Receipt?, owner: String) throws {
        let data = try JSONEncoder().encode(Record(schema: 1, owner: owner, phase: pending == nil ? .ready : .pending, pending: pending))
        guard data.count <= 1_048_576 else { throw CocoaError(.fileWriteOutOfSpace) }
        try storage.write(data, owner: owner)
        states[owner] = pending.map(Status.pending) ?? .ready
    }
}
