import Foundation

@MainActor private final class MemoryCheckouts: QuestionCheckoutPersistence {
    var values: [String: Data] = [:]
    var writeFails = false
    var readFails = false
    var writes = 0
    func read(owner: String) throws -> Data? {
        if readFails { throw CocoaError(.fileReadNoPermission) }; return values[owner]
    }
    func write(_ data: Data, owner: String) throws {
        writes += 1
        if writeFails { throw CocoaError(.fileWriteOutOfSpace) }; values[owner] = data
    }
    func remove(owner: String) throws { values.removeValue(forKey: owner) }
}

private enum FixtureFailure: Error { case uncertain }
@MainActor private final class HeldStore {
    var continuation: CheckedContinuation<QuestionCheckout.StoreResult, Never>?
    func open() async -> QuestionCheckout.StoreResult { await withCheckedContinuation { continuation = $0 } }
    func wait() async {
        let end = ContinuousClock.now.advanced(by: .seconds(3))
        while continuation == nil, ContinuousClock.now < end { await Task.yield() }
        precondition(continuation != nil, "Fake store was never reached")
    }
}

@main enum QuestionCheckoutChecks {
    @MainActor static func main() async throws {
        let a = "fixture-account-A", b = "fixture-account-B"
        func before(_ balance: Int) -> QuestionCheckout.Snapshot { .init(balance: balance, transactions: ["fixture-old"]) }
        func after(_ balance: Int) -> QuestionCheckout.Snapshot { .init(balance: balance, transactions: ["fixture-old", "fixture-new"]) }
        let memory = MemoryCheckouts(), model = QuestionCheckout(storage: memory)
        var opened = 0
        precondition(model.needsCheck(owner: a), "An unloaded account cannot offer checkout before reading its recovery metadata")
        let paid = await model.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(3) }, open: {
            opened += 1
            let cold = QuestionCheckout(storage: memory); cold.reload(owner: a)
            precondition(cold.receipt(owner: a)?.previousBalance == 3 && cold.receipt(owner: a)?.questions == 4,
                         "The recovery record must already survive restart when checkout opens")
            return .paid
        }, reconcile: { after(7) })
        precondition(paid == .delivered && opened == 1 && model.status(owner: a) == .ready)
        let coldReady = QuestionCheckout(storage: memory); coldReady.reload(owner: a)
        precondition(coldReady.status(owner: a) == .ready)

        let uncertain = await model.purchase(owner: a, product: .seeker, isCurrent: { true }, balance: { before(7) }, open: {
            opened += 1; throw FixtureFailure.uncertain
        }, reconcile: { preconditionFailure("An unknown store response cannot claim delivery") })
        precondition(uncertain == .pending && model.needsCheck(owner: a))
        let coldPending = QuestionCheckout(storage: memory)
        let duplicate = await coldPending.purchase(owner: a, product: .luminary, isCurrent: { true }, balance: { before(7) }, open: {
            preconditionFailure("A pending checkout must block a second charge after restart")
        }, reconcile: { nil })
        precondition(duplicate == .pending)
        let insufficient = await coldPending.check(owner: a, isCurrent: { true }, reconcile: { after(18) })
        precondition(!insufficient && coldPending.needsCheck(owner: a))
        let unrelatedCredit = await coldPending.check(owner: a, isCurrent: { true }, reconcile: { before(100) })
        precondition(!unrelatedCredit, "An unrelated credit without a new verified pack transaction cannot release checkout")
        let confirmed = await coldPending.check(owner: a, isCurrent: { true }, reconcile: { after(19) })
        precondition(confirmed && !coldPending.needsCheck(owner: a))

        let waiting = await coldPending.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(7) }, open: { .paid }, reconcile: {
            .init(balance: 30, transactions: after(30).transactions, purchaseConfirmed: false)
        })
        precondition(waiting == .pending, "An unrelated balance increase cannot override the server's negative confirmation")
        let noNewTransaction = await coldPending.check(owner: a, isCurrent: { true }, reconcile: {
            .init(balance: 30, transactions: before(30).transactions, purchaseConfirmed: true)
        })
        precondition(!noNewTransaction)
        let alreadySpent = await coldPending.check(owner: a, isCurrent: { true }, reconcile: {
            .init(balance: 1, transactions: after(1).transactions, purchaseConfirmed: true)
        })
        precondition(alreadySpent && !coldPending.needsCheck(owner: a))

        // Initial disk failure cannot open StoreKit. A failed cleanup cannot remove the hold.
        memory.writeFails = true
        let diskFailure = await coldPending.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(0) }, open: {
            preconditionFailure("Checkout opened without a durable recovery record")
        }, reconcile: { after(4) })
        if case .failure = diskFailure { } else { preconditionFailure("Initial persistence failure must be reported") }
        memory.writeFails = false
        let cancelled = await coldPending.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(0) }, open: { .cancelled }, reconcile: { nil })
        precondition(cancelled == .cancelled && !coldPending.needsCheck(owner: a))
        let rejected = await coldPending.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(0) }, open: { .rejected("Purchases disabled") }, reconcile: {
            preconditionFailure("A definitive rejection cannot claim delivery")
        })
        precondition(rejected == .failure("Purchases disabled") && !coldPending.needsCheck(owner: a))
        let cleanupFailure = await coldPending.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(0) }, open: {
            memory.writeFails = true; return .cancelled
        }, reconcile: { nil })
        precondition(cleanupFailure == .pending && coldPending.needsCheck(owner: a))
        memory.writeFails = false
        let anotherAccount = await coldPending.purchase(owner: b, product: .starter, isCurrent: { true }, balance: { before(0) }, open: { .paid }, reconcile: { after(4) })
        precondition(anotherAccount == .delivered && coldPending.needsCheck(owner: a))

        // Ordinary account changes and A/B/A epochs are checked across all asynchronous gates.
        let raceStorage = MemoryCheckouts(), races = QuestionCheckout(storage: raceStorage)
        var epoch = UUID(); let originalEpoch = epoch
        var reconciles = 0
        let switched = await races.purchase(owner: a, product: .starter, isCurrent: { epoch == originalEpoch }, balance: { before(0) }, open: {
            epoch = UUID(); return .paid
        }, reconcile: { reconciles += 1; return after(4) })
        precondition(switched == .pending && reconciles == 0 && races.needsCheck(owner: a))
        let beforeStorage = MemoryCheckouts(), beforeModel = QuestionCheckout(storage: beforeStorage)
        var current = true
        let preflightChange = await beforeModel.purchase(owner: a, product: .starter, isCurrent: { current }, balance: { current = false; return before(0) }, open: {
            preconditionFailure("A stale preflight opened the store")
        }, reconcile: { after(4) })
        if case .failure = preflightChange { } else { preconditionFailure("Changed preflight should fail") }
        precondition(beforeStorage.values.isEmpty)

        let heldStorage = MemoryCheckouts(), heldModel = QuestionCheckout(storage: heldStorage), held = HeldStore()
        let pendingTask = Task { await heldModel.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(0) }, open: held.open, reconcile: { after(4) }) }
        await held.wait()
        let simultaneous = await heldModel.purchase(owner: b, product: .starter, isCurrent: { true }, balance: { before(0) }, open: {
            preconditionFailure("Overlapping checkout reached the store")
        }, reconcile: { after(4) })
        if case .failure = simultaneous { } else { preconditionFailure("Concurrent checkout must be refused") }
        let simultaneousCheck = await heldModel.check(owner: a, isCurrent: { true }, reconcile: {
            preconditionFailure("A balance check raced the open store sheet")
        })
        precondition(!simultaneousCheck)
        pendingTask.cancel(); held.continuation!.resume(returning: .paid)
        let cancelledCaller = await pendingTask.value
        precondition(cancelledCaller == .pending && heldModel.needsCheck(owner: a))

        // An old check cannot clear a later attempt after another check already settled it.
        var lateReply: CheckedContinuation<QuestionCheckout.Snapshot?, Never>?
        let lateCheck = Task {
            await heldModel.check(owner: a, isCurrent: { true }, reconcile: {
                await withCheckedContinuation { lateReply = $0 }
            })
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while lateReply == nil, ContinuousClock.now < deadline { await Task.yield() }
        precondition(lateReply != nil)
        let settledFirst = await heldModel.check(owner: a, isCurrent: { true }, reconcile: { after(4) })
        precondition(settledFirst)
        _ = await heldModel.purchase(owner: a, product: .seeker, isCurrent: { true }, balance: { before(4) }, open: {
            throw FixtureFailure.uncertain
        }, reconcile: { nil })
        let laterReceipt = heldModel.receipt(owner: a)!
        lateReply!.resume(returning: after(100))
        let staleCheck = await lateCheck.value
        precondition(!staleCheck && heldModel.receipt(owner: a) == laterReceipt)

        // Newer, malformed, mismatched and oversized data is retained and never treated as empty.
        let invalid = [Data("broken".utf8), Data(repeating: 0, count: 1_048_577),
            Data("{\"schema\":2,\"owner\":\"\(a)\"}".utf8),
            Data("{\"schema\":1,\"owner\":\"\(a)\"}".utf8),
            Data("{\"schema\":1,\"owner\":\"\(b)\"}".utf8)]
        for bytes in invalid {
            let broken = MemoryCheckouts(); broken.values[a] = bytes
            let guarded = QuestionCheckout(storage: broken)
            let denied = await guarded.purchase(owner: a, product: .starter, isCurrent: { true }, balance: { before(0) }, open: {
                preconditionFailure("Unreadable recovery metadata allowed another charge")
            }, reconcile: { after(4) })
            precondition(denied == .pending && guarded.status(owner: a) == .unreadable && broken.values[a] == bytes && broken.writes == 0)
        }
        let locked = MemoryCheckouts(); locked.readFails = true
        let unavailable = QuestionCheckout(storage: locked); unavailable.reload(owner: a)
        precondition(unavailable.status(owner: a) == .unreadable)
        locked.readFails = false; unavailable.reload(owner: a)
        precondition(unavailable.status(owner: a) == .ready)

        let legacy = Data("{\"uid\":\"\(a)\",\"previousBalance\":2,\"questions\":12}".utf8)
        let migratedStorage = MemoryCheckouts()
        let migrated = QuestionCheckout(storage: migratedStorage, legacy: { $0 == a ? legacy : nil })
        migrated.reload(owner: a)
        precondition(migrated.receipt(owner: a)?.product == .seeker)
        let deliveredLegacy = await migrated.check(owner: a, isCurrent: { true }, reconcile: { before(14) })
        precondition(deliveredLegacy)
        let migratedAgain = QuestionCheckout(storage: migratedStorage, legacy: { _ in legacy }); migratedAgain.reload(owner: a)
        precondition(migratedAgain.status(owner: a) == .ready, "The durable empty record prevents an old legacy receipt reappearing")
        for amount in [-1, Int.max] {
            let bytes = Data("{\"uid\":\"\(a)\",\"previousBalance\":\(amount),\"questions\":4}".utf8)
            let unsafe = QuestionCheckout(storage: MemoryCheckouts(), legacy: { _ in bytes }); unsafe.reload(owner: a)
            precondition(unsafe.status(owner: a) == .unreadable)
        }

        // The real atomic file adapter, in a disposable directory; no production preferences.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbitara-checkout-fixture-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = QuestionCheckoutStorage(directory: directory)
        let disk = QuestionCheckout(storage: files)
        _ = await disk.purchase(owner: a, product: .devoted, isCurrent: { true }, balance: { before(1) }, open: { throw FixtureFailure.uncertain }, reconcile: { nil })
        let diskRestart = QuestionCheckout(storage: files); diskRestart.reload(owner: a)
        precondition(diskRestart.receipt(owner: a)?.questions == 20)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        precondition(names.count == 1 && !names[0].contains(a))
        diskRestart.eraseAccount(owner: a)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        precondition(remaining.isEmpty)
        print("Question checkout checks passed: durable-before-store ordering, restart/duplicate protection, delivery reconciliation, cancellation/cleanup failures, account epochs, overlapping work, corruption/lock handling, legacy migration and atomic temporary files. Fake store/balance only.")
    }
}
