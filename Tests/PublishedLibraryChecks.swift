import Foundation

@MainActor private final class FeedHarness: PublishedLibraryPersistence {
    var saved: PublishedLibrarySnapshot?
    var failSave = false
    var installed: String?
    var next: String? = "valid:new"
    var fetches = 0
    var pause = false
    var continuation: CheckedContinuation<String?, Never>?
    func load() throws -> PublishedLibrarySnapshot? { saved }
    func save(_ value: PublishedLibrarySnapshot) throws {
        if failSave { throw CocoaError(.fileWriteNoPermission) }; saved = value
    }
    func apply(_ raw: String) -> LibraryFeedApplication {
        guard raw.hasPrefix("valid:") || raw == "empty" else { return .invalid }
        guard raw != installed else { return .unchanged }
        installed = raw; return .changed
    }
    func fetch() async -> String? {
        fetches += 1
        if pause { pause = false; return await withCheckedContinuation { continuation = $0 } }
        return next
    }
    func wait() async {
        for _ in 0..<1000 { if continuation != nil { return }; await Task.yield() }
        preconditionFailure("Expected a suspended feed request")
    }
}

@main enum PublishedLibraryChecks {
    @MainActor static func main() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let h = FeedHarness(); h.saved = .init(raw: "valid:cached", fetchedAt: now.addingTimeInterval(-100))
        let model = PublishedLibraryStore(cache: h, fetch: h.fetch, apply: h.apply)
        await model.refresh(now: now)
        precondition(h.installed == "valid:cached" && h.fetches == 0 && model.revision == 1)
        await model.refresh(now: now.addingTimeInterval(201))
        precondition(h.fetches == 1 && h.installed == "valid:new" && h.saved?.raw == "valid:new")
        let committed = h.saved
        h.next = "malformed"
        await model.refresh(force: true, now: now.addingTimeInterval(202))
        precondition(h.installed == "valid:new" && h.saved == committed)
        h.next = nil
        await model.refresh(force: true, now: now.addingTimeInterval(203))
        precondition(h.installed == "valid:new" && h.saved == committed)
        h.next = "empty"
        await model.refresh(force: true, now: now.addingTimeInterval(204))
        precondition(h.installed == "empty" && h.saved?.raw == "empty", "A valid removal snapshot must replace editorial content")
        h.pause = true
        let stale = Task { await model.refresh(force: true, now: now.addingTimeInterval(205)) }
        await h.wait()
        let count = h.fetches
        await model.refresh(force: true, now: now.addingTimeInterval(206))
        precondition(h.fetches == count, "Concurrent refreshes must coalesce")
        model.cancel(); h.next = "valid:latest"
        await model.refresh(now: now.addingTimeInterval(206))
        precondition(h.installed == "valid:latest")
        h.continuation!.resume(returning: "valid:stale"); h.continuation = nil
        await stale.value
        precondition(h.installed == "valid:latest" && h.saved?.raw == "valid:latest" && !model.isRefreshing)
        h.pause = true
        let cancelled = Task { await model.refresh(force: true, now: now.addingTimeInterval(207)) }
        await h.wait(); cancelled.cancel()
        h.continuation!.resume(returning: "valid:cancelled"); h.continuation = nil
        await cancelled.value
        precondition(h.installed == "valid:latest" && !model.isRefreshing)
        h.failSave = true; h.next = "valid:memory"
        await model.refresh(force: true, now: now.addingTimeInterval(208))
        precondition(h.installed == "valid:memory" && h.saved?.raw == "valid:latest")
        let rollback = FeedHarness(); rollback.saved = .init(raw: "valid:future-cache", fetchedAt: now.addingTimeInterval(1000))
        let clock = PublishedLibraryStore(cache: rollback, fetch: rollback.fetch, apply: rollback.apply)
        await clock.refresh(now: now)
        precondition(rollback.fetches == 1 && rollback.installed == "valid:new")

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("editorial-check-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("feed.json"), cache = PublishedLibraryCache(file: file)
        let initial = try cache.load(); precondition(initial == nil)
        let valid = PublishedLibrarySnapshot(raw: "valid:kept", fetchedAt: now)
        try cache.save(valid)
        let loaded = try cache.load(); precondition(loaded == valid)
        let bytes = try Data(contentsOf: file)
        do { try cache.save(.init(raw: String(repeating: "x", count: 1_048_577), fetchedAt: now)); preconditionFailure("Oversized snapshot accepted") } catch {}
        let kept = try Data(contentsOf: file); precondition(kept == bytes)
        try Data("corrupt".utf8).write(to: file)
        do { _ = try cache.load(); preconditionFailure("Corrupt cache accepted") } catch {}
        try Data(repeating: 0, count: 2_000_001).write(to: file)
        do { _ = try cache.load(); preconditionFailure("Oversized cache accepted") } catch {}
        print("Published library checks passed: last-good cache, throttle, explicit removals, invalid/offline retention, coalescing, cancellation/late responses, clock rollback, write failure, bounded real cache and recovery. Fake transport and temporary files only.")
    }
}
