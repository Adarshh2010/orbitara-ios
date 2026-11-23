import Foundation

@MainActor final class TimelineHarness {
    var uid = "reader-A"
    var fetches: [(String, String)] = []
    var replies: [String: PublishedReading] = [:]
    var cached: [String: PublishedReading] = [:]
    var delayed = false
    var pending: [(String, CheckedContinuation<PublishedReading?, Never>)] = []
    func fetch(sign: String, key: String) async -> PublishedReading? {
        fetches.append((sign, key))
        if delayed { return await withCheckedContinuation { pending.append((key, $0)) } }
        return replies[key]
    }
    func releaseAll() {
        let waiting = pending; pending = []
        for (key, continuation) in waiting { continuation.resume(returning: replies[key]) }
    }
}

@main enum ReadingTimelineChecks {
    static func expect(_ value: Bool, _ message: String = "Timeline check failed") { precondition(value, message) }
    @MainActor static func wait(_ condition: () -> Bool) async {
        for _ in 0..<1000 { if condition() { return }; await Task.yield() }
        preconditionFailure("Timeline did not settle")
    }

    @MainActor static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbitara-reading-check-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = ReadingRecordStorage(directory: directory)
        let h = TimelineHarness()
        let older = KeptReading(dateKey: "2026-10-22", headline: "Kept on Thursday", text: "Exactly the words seen here.")
        let newer = KeptReading(dateKey: "2026-10-23", headline: "Kept on Friday", text: "The next reading.")
        var mergeInputs: [KeptReading] = []
        var nextMerge = [older]
        let records = ReadingRecordStore(storage: storage, account: { h.uid }, merge: { existing, day in
            mergeInputs.append(day); return nextMerge
        })
        expect(records.days.isEmpty && !records.loadFailed)
        expect(records.record(older, expectedAccount: h.uid))
        expect(records.days == [older] && mergeInputs == [older])
        expect(try storage.load(uid: h.uid) == [older])
        let firstFile = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first!
        expect(!firstFile.lastPathComponent.contains(h.uid), "Account IDs are not file names")
        let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: firstFile)) as! [String: Any]
        expect(Set(envelope.keys) == ["owner", "days"])
        expect(Set((envelope["days"] as! [[String: Any]])[0].keys) == ["dateKey", "headline", "text"])
        nextMerge = [newer, older]
        expect(records.record(newer, expectedAccount: h.uid))
        let revision = records.revision
        expect(records.record(newer, expectedAccount: h.uid) && records.revision == revision, "Identical records don't rewrite storage")
        expect(!records.record(older, expectedAccount: "different"))
        let leaked = KeptReading(dateKey: "2026-10-20", headline: "Broken", text: "REPLY WITH STRICTLY 150 WORDS")
        expect(!records.record(leaked, expectedAccount: h.uid))
        expect(mergeInputs.count == 3, "A mismatched account never reaches the merge boundary")

        h.uid = "reader-B"; records.reset(for: h.uid)
        expect(records.days.isEmpty)
        try storage.save([newer], uid: h.uid)
        records.reload(); expect(records.days == [newer])
        h.uid = "reader-A"; records.reset(for: h.uid)
        expect(records.days == [newer, older])

        // Corrupt and oversized files stay on disk; recording must not erase the old artifact.
        try Data("broken".utf8).write(to: firstFile)
        records.reload()
        expect(records.loadFailed && !records.record(older, expectedAccount: h.uid))
        expect(try Data(contentsOf: firstFile) == Data("broken".utf8))
        try Data(repeating: 65, count: 8_000_001).write(to: firstFile)
        records.reload(); expect(records.loadFailed)
        expect((try firstFile.resourceValues(forKeys: [.fileSizeKey])).fileSize == 8_000_001)
        try storage.save([newer, older], uid: h.uid)
        records.reload(); expect(!records.loadFailed && records.days == [newer, older])

        // Copying another account's file under this account's name fails the envelope check.
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let secondFile = files.first { $0 != firstFile }!
        try Data(contentsOf: firstFile).write(to: secondFile)
        do { _ = try storage.load(uid: "reader-B"); preconditionFailure("Mismatched envelope accepted") } catch {}
        try storage.save([newer], uid: "reader-B")

        // A write failure leaves the in-memory words intact and is visible to Home.
        let impossible = directory.appendingPathComponent("not-a-folder")
        try Data("file".utf8).write(to: impossible)
        let failed = ReadingRecordStore(storage: .init(directory: impossible), account: { h.uid }, merge: { _, _ in [older] })
        expect(!failed.record(older, expectedAccount: h.uid) && failed.saveFailed && failed.days.isEmpty)

        let window = ["2026-10-24", "2026-10-23", "2026-10-22", "2026-10-21", "2026-10-20", "2026-10-19", "2026-10-18"]
        let model = ReadingTimelineModel(account: { h.uid }, records: records, dates: { _ in window },
            cached: { _, key in h.cached[key] }, fetch: { sign, key in await h.fetch(sign: sign, key: key) })
        h.cached["2026-10-21"] = .init(headline: "Cached publication", text: "Never opened on this phone.")
        h.replies["2026-10-20"] = .init(headline: "Published", text: "The actual published reading.")
        h.replies["2026-10-19"] = .init(headline: "Empty", text: " \n ")
        await model.load(sign: "Taurus", today: window[0])
        expect(model.isForCurrentAccount && !model.isLoading)
        expect(model.days["2026-10-22"]?.seenHere == true)
        expect(model.days["2026-10-22"]?.text == older.text)
        expect(model.days["2026-10-21"]?.seenHere == false && model.days["2026-10-20"]?.seenHere == false)
        expect(model.days["2026-10-19"] == nil && model.days["2026-10-18"] == nil, "Missing/empty days do not get substitutes")
        expect(h.fetches.map(\.1).sorted() == ["2026-10-18", "2026-10-19", "2026-10-20"])
        expect(!h.fetches.contains { $0.1 == window[0] }, "The timeline never fetches/generates today's reading")
        expect(model.available.map(\.dateKey) == ["2026-10-23", "2026-10-22", "2026-10-21", "2026-10-20"])
        expect(try storage.load(uid: "reader-A") == [newer, older], "Fetching missed days does not mark them seen")

        try storage.save([newer, older, leaked], uid: h.uid)
        records.reload()
        h.replies["2026-10-20"] = .init(headline: "Reply with strictly 150 words", text: "The published words are intact.")
        await model.load(sign: "Taurus", today: window[0])
        expect(model.days["2026-10-20"]?.text == "The published words are intact.")
        expect(model.days["2026-10-20"]?.headline == "" && model.days["2026-10-20"]?.seenHere == false)
        expect(try storage.load(uid: "reader-A") == [newer, older, leaked], "Filtering never rewrites history")
        try storage.save([newer, older], uid: h.uid)
        records.reload()

        h.delayed = true; h.fetches = []
        let oldTask = Task { await model.load(sign: "Taurus", today: window[0]) }
        await wait { h.pending.count == 3 }
        h.uid = "reader-B"; records.reset(for: h.uid)
        expect(!model.isForCurrentAccount)
        h.releaseAll(); await oldTask.value
        expect(!model.isForCurrentAccount && model.days["2026-10-20"] == nil, "Old-account publications cannot repopulate the next timeline")

        // A superseded sign load must not apply its response after the next load.
        h.delayed = false; h.uid = "reader-A"
        h.delayed = true
        let replaced = Task { await model.load(sign: "Taurus", today: window[0]) }
        await wait { h.pending.count == 3 }
        h.delayed = false; h.cached = [:]; h.replies = [:]
        await model.load(sign: "Virgo", today: window[0])
        h.replies["2026-10-20"] = .init(headline: "Old Taurus", text: "Must not appear")
        h.releaseAll(); await replaced.value
        expect(model.days["2026-10-20"] == nil)

        h.delayed = true
        let cancelled = Task { await model.load(sign: "Virgo", today: window[0]) }
        await wait { h.pending.count == 4 }
        model.cancel(); h.releaseAll(); await cancelled.value
        expect(!model.isLoading && model.days["2026-10-20"] == nil)
        records.clear(uid: "reader-A")
        let nextAccountWords = try storage.load(uid: "reader-B")
        expect(records.days.isEmpty && nextAccountWords == [newer])
        expect(ReadingDates.date("2024-02-29", zone: TimeZone(secondsFromGMT: 0)!) != nil)
        expect(ReadingDates.date("2026-02-30") == nil)
        print("Timeline checks passed: protected storage IO, account separation, corrupt-file preservation, policy handoff, seen/published priority, gaps, cancellation and stale results.")
    }
}
