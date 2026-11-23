import Foundation

@MainActor private final class SignalDisk: DailyLoopOwnedPersistence {
    var files: [String: Data] = [:]
    var reads = 0, writes = 0
    var readFails = false, writeFails = false, afterWriteFails = false, removeFails = false
    var onRead: (() -> Void)?, onWrite: (() -> Void)?
    func read(owner: String) throws -> Data? {
        reads += 1
        if readFails { throw CocoaError(.fileReadNoPermission) }
        let data = files[owner]; let action = onRead; onRead = nil; action?(); return data
    }
    func write(_ data: Data, owner: String) throws {
        writes += 1
        if writeFails { throw CocoaError(.fileWriteNoPermission) }
        let action = onWrite; onWrite = nil; action?()
        files[owner] = data
        if afterWriteFails { throw CocoaError(.fileWriteUnknown) }
    }
    func remove(owner: String) throws {
        if removeFails { throw CocoaError(.fileWriteNoPermission) }
        files.removeValue(forKey: owner)
    }
}
@MainActor private final class SignalHarness {
    let disk = SignalDisk()
    var lease: DailyLoopSignalLease? = .init(session: .init(owner: "fixture-A", epoch: UUID()), consent: UUID(), allowsQuestions: true)
    var enabled = true, unlocked = true
    var now = ISO8601DateFormatter().date(from: "2026-11-08T08:00:00Z")!
    func make() -> DailyLoopSignalsStore {
        .init(storage: disk, current: { self.enabled ? self.lease : nil }, available: { self.unlocked }, now: { self.now }, zone: { TimeZone(secondsFromGMT: 0)! })
    }
}
@main enum DailyLoopSignalsChecks {
    @MainActor static func main() throws {
        let h = SignalHarness(), store = h.make(), a = h.lease!
        h.enabled = false
        precondition(!store.recordOpen(expected: a) && store.snapshot(expected: a) == nil)
        precondition(h.disk.reads == 0 && h.disk.writes == 0, "Disabled recording accessed disk")
        h.enabled = true
        for _ in 0..<4 { precondition(store.recordOpen(expected: a)) }
        precondition(store.snapshot(expected: a)?.typicalHour(in: 6...11) == 8)
        for _ in 0..<500 { precondition(store.recordOpen(expected: a)) }
        precondition(store.snapshot(expected: a)!.hours.reduce(0,+) <= 401)
        precondition(store.setFollowUp("A private follow-up", expected: a))
        precondition(store.recordQuestion("  First\nprivate   question  ", category: "Growth", expected: a))
        precondition(store.snapshot(expected: a)?.openQuestion == nil)
        for index in 0..<8 { precondition(store.recordQuestion("PRIVATE_WORDS question \(index)", category: "Growth", expected: a)) }
        precondition(store.recordQuestion("PRIVATE_WORDS question 7", category: "Growth", expected: a))
        let q = store.snapshot(expected: a)!
        precondition(q.questions.count == 6 && q.questions.first?.text == "PRIVATE_WORDS question 7")
        precondition(store.setFollowUp(String(repeating: "👩‍👧‍👦", count: 50), expected: a))
        precondition(store.snapshot(expected: a)!.openQuestion!.text.utf16.count <= 160)
        precondition(!store.snapshot(expected: a)!.openQuestion!.text.contains("�"))
        precondition(store.recordSent(id: "receipt-1", beat: .card, expected: a))
        precondition(!store.recordSent(id: "receipt-1", beat: .person, expected: a))
        precondition(store.recordSent(id: "receipt-2", beat: .card, expected: a))
        precondition(store.recordOpened(id: "receipt-1", expected: a))
        precondition(!store.recordOpened(id: "receipt-1", expected: a) && !store.recordOpened(id: "unknown", expected: a))
        let stats = store.snapshot(expected: a)!.learning[.card]!
        precondition(stats.sent == 2 && stats.opened == 1)
        let yesterday = h.now.addingTimeInterval(-86_400)
        precondition(store.recordSent(id: "late-observation", beat: .sky, deliveredAt: yesterday, expected: a))
        let observed = store.snapshot(expected: a)!
        precondition(observed.receipts.first?.id == "late-observation" && observed.receipts.first?.at == yesterday)
        precondition(observed.previousBeats == [.card], "A late observation must not replace the latest day")
        precondition(!store.recordSent(id: "future-observation", beat: .sky, deliveredAt: h.now + 1, expected: a))
        precondition((0..<4).map { _ in store.selectVariant(beat: .card, count: 3, expected: a)! } == [0,1,2,0])
        let restart = h.make()
        precondition(restart.snapshot(expected: a)?.questions == store.snapshot(expected: a)?.questions)
        precondition(!restart.recordSent(id: "receipt-1", beat: .card, expected: a), "Relaunch forgot delivery deduplication")
        h.unlocked = false
        let reads = h.disk.reads
        precondition(restart.snapshot(expected: a) == nil && !restart.recordOpen(expected: a) && h.disk.reads == reads)
        h.unlocked = true
        let b = DailyLoopSignalLease(session: .init(owner: "fixture-B", epoch: UUID()), consent: UUID(), allowsQuestions: true)
        h.lease = b
        precondition(!store.recordQuestion("A late private question", category: "Love", expected: a))
        precondition(store.snapshot(expected: b)?.questions.isEmpty == true)
        h.lease = .init(session: a.session, consent: UUID(), allowsQuestions: true)
        precondition(!store.setFollowUp("Old consent callback", expected: a))
        h.lease = a
        h.now = h.now.addingTimeInterval(5 * 86_400)
        precondition(restart.snapshot(expected: a)?.questions.isEmpty == true && restart.snapshot(expected: a)?.openQuestion == nil)
        let decoded = try JSONDecoder().decode(DailyLoopSignalRecord.self, from: h.disk.files[a.owner]!)
        precondition(decoded.questions.isEmpty && decoded.openQuestion == nil, "Expired private text stayed on disk after pruning")
        h.disk.removeFails = true
        precondition(!store.clear(owner: a.owner) && store.snapshot(expected: a) == nil)
        h.disk.removeFails = false
        precondition(store.clear(owner: a.owner) && h.disk.files[a.owner] == nil)

        // Every invalid/unknown record stays byte-for-byte intact, including attempted writes.
        let base = try JSONEncoder().encode(DailyLoopSignalRecord(owner: a.owner, now: h.now))
        var invalid: [Data] = [Data("corrupt".utf8), Data(repeating: 0, count: 65_537)]
        for key in ["schema", "owner", "futureField", "hours", "questions"] {
            var root = try JSONSerialization.jsonObject(with: base) as! [String: Any]
            switch key {
            case "schema": root[key] = 2
            case "owner": root[key] = "foreign-owner"
            case "futureField": root[key] = "must be preserved"
            case "hours": root[key] = [Int.max]
            default: root[key] = [["text":"private", "category":"Growth", "at":0, "futureField":true]]
            }
            invalid.append(try JSONSerialization.data(withJSONObject: root))
        }
        for data in invalid {
            h.disk.files[a.owner] = data
            let fresh = h.make(), writes = h.disk.writes
            precondition(fresh.snapshot(expected: a) == nil && !fresh.recordOpen(expected: a))
            precondition(h.disk.files[a.owner] == data && h.disk.writes == writes, "Invalid/future data was overwritten")
        }
        h.disk.files[a.owner] = base; h.disk.readFails = true
        precondition(h.make().snapshot(expected: a) == nil)
        h.disk.readFails = false
        let partial = h.make()
        h.disk.afterWriteFails = true
        precondition(!partial.recordSent(id: "actually-written", beat: .sky, expected: a))
        h.disk.afterWriteFails = false
        precondition(partial.snapshot(expected: a)?.receipts.first?.id == "actually-written", "Partial write failure reused a stale memory cache")
        precondition(!partial.recordSent(id: "actually-written", beat: .sky, expected: a))

        let interrupted = h.make()
        h.disk.onWrite = { _ = interrupted.clear(owner: a.owner); h.lease = b }
        precondition(!interrupted.recordQuestion("Interrupted private text", category: "Love", expected: a))
        precondition(h.disk.files[a.owner] == nil && interrupted.snapshot(expected: b)?.questions.isEmpty == true)
        h.lease = a; h.disk.files[a.owner] = base
        let readRace = h.make()
        h.disk.onRead = { _ = readRace.clear(owner: a.owner) }
        precondition(readRace.snapshot(expected: a) == nil && h.disk.files[a.owner] == nil, "A late read resurrected erased history")

        // The bounded histories and their exact age cutoffs survive a process restart.
        let bounded = SignalHarness(), history = bounded.make(), lease = bounded.lease!
        for index in 0..<140 {
            precondition(history.recordSent(id: "bounded-\(index)", beat: .card, expected: lease))
        }
        precondition(bounded.make().snapshot(expected: lease)?.receipts.count == 128)
        precondition(!history.recordOpened(id: "bounded-0", expected: lease), "Evicted receipts should not count as opens")
        precondition(history.recordQuestion("A question at the age boundary", category: "Growth", expected: lease))
        precondition(history.setFollowUp("A follow-up at the age boundary", expected: lease))
        bounded.now += 48 * 3600
        precondition(history.snapshot(expected: lease)?.followUp(now: bounded.now) != nil)
        bounded.now += 1
        precondition(history.snapshot(expected: lease)?.openQuestion == nil)
        bounded.now += 48 * 3600 - 1
        precondition(history.snapshot(expected: lease)?.recentQuestion(now: bounded.now) != nil)
        bounded.now += 1
        precondition(history.snapshot(expected: lease)?.questions.isEmpty == true)
        for _ in 0..<25 { precondition(history.recordOpen(expected: lease)); bounded.now += 86_400 }
        let days = history.snapshot(expected: lease)!.activeDays
        precondition(days.count == 21 && days == days.sorted(by: >) && Set(days).count == 21)
        bounded.now += 2 * 86_400
        precondition(bounded.make().snapshot(expected: lease)?.receipts.isEmpty == true)

        // A failed pre-commit write cannot publish new text, and consent changes during reads
        // cannot authorize the callback whose lease was captured before the read started.
        let failures = SignalHarness(), failedStore = failures.make(), initial = failures.lease!
        failures.disk.writeFails = true
        precondition(!failedStore.recordQuestion("Must not appear in memory", category: "Growth", expected: initial))
        failures.disk.writeFails = false
        precondition(failedStore.snapshot(expected: initial)?.questions.isEmpty == true)
        failures.disk.onRead = { failures.lease = .init(session: initial.session, consent: UUID(), allowsQuestions: true) }
        precondition(failures.make().snapshot(expected: initial) == nil)
        failures.now = Date(timeIntervalSince1970: .nan)
        let writesBeforeInvalidClock = failures.disk.writes
        precondition(!failures.make().recordOpen(expected: failures.lease!))
        precondition(failures.disk.writes == writesBeforeInvalidClock)

        var tie = DailyLoopSignalRecord(owner: "fixture", now: h.now)
        tie.hours[7] = 2; tie.hours[9] = 2
        precondition(tie.typicalHour(in: 6...11) == 7, "Tied hours should match Android's earliest-hour choice")

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbitara-signals-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = DailyLoopSignalStorage(directory: directory), owner = "../fixture-private-owner"
        try files.write(Data("private fixture".utf8), owner: owner)
        let paths = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        precondition(paths.count == 1 && paths[0].deletingPathExtension().lastPathComponent.count == 64 && !paths[0].lastPathComponent.contains("owner"))
        let stored = try files.read(owner: owner)
        let resourceValues = try paths[0].resourceValues(forKeys: [.isExcludedFromBackupKey])
        precondition(stored == Data("private fixture".utf8))
        precondition(resourceValues.isExcludedFromBackup == true)
        try files.remove(owner: owner)
        let removed = try files.read(owner: owner)
        precondition(removed == nil)
        print("DailyLoop signals passed: consent/session/lock gates, bounded learning/questions/receipts, restart deduplication, expiry, corruption/future preservation, cleanup/read/write races and real temporary-file backup exclusion. No app data or notifications touched.")
    }
}
