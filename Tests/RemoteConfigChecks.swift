import Foundation
import Observation

@MainActor final class ConfigHarness {
    var uid = "reader"
    var instant = Date(timeIntervalSince1970: 1_000_000)
    var replies: [Data?] = []
    var suspended: [CheckedContinuation<Data?, Never>] = []
    var delayed = false
    var count = 0
    func fetch() async -> Data? {
        count += 1
        if delayed { return await withCheckedContinuation { suspended.append($0) } }
        precondition(!replies.isEmpty)
        return replies.removeFirst()
    }
}

final class ObservationSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func fire() { lock.lock(); value = true; lock.unlock() }
    var fired: Bool { lock.lock(); defer { lock.unlock() }; return value }
}

@main enum RemoteConfigChecks {
    static func expect(_ value: Bool, _ message: String = "Config check failed") { precondition(value, message) }
    // The parser is an injected boundary here. The actual shared parser has Android parity tests.
    static func decode(_ data: Data) -> RemoteConfigSnapshot? {
        guard let value = String(data: data, encoding: .utf8), value.hasPrefix("edition:") else { return nil }
        let id = String(value.dropFirst(8))
        return .init(flags: ["tarot": false], maintenance: id == "maintenance",
            announcement: .init(id: id, title: "News", body: "Details", link: "orbitara://tarot", level: "info"))
    }
    @MainActor static func wait(_ check: () -> Bool) async {
        for _ in 0..<1000 { if check() { return }; await Task.yield() }
        preconditionFailure("Config did not settle")
    }
    @MainActor static func main() async {
        let suite = "orbitara.config.check.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let h = ConfigHarness()
        func make() -> RemoteConfigStore {
            RemoteConfigStore(defaults: defaults, account: { h.uid }, fetch: { await h.fetch() }, decode: decode, now: { h.instant })
        }
        func data(_ id: String) -> Data { Data("edition:\(id)".utf8) }
        let model = make()
        expect(model.isEnabled("tarot") && model.announcement == nil)
        h.replies = [data("first")]
        expect(await model.refresh())
        expect(!model.isEnabled("tarot") && model.isEnabled("unknown"))
        expect(model.announcement?.id == "first" && !model.refreshFailed && !model.isRefreshing)
        let throttled = await model.refresh()
        expect(!throttled && h.count == 1, "Foreground reads are throttled")

        // Dismissal must invalidate observations, survive relaunch, and target an exact edition.
        let observedDismissal = ObservationSignal()
        withObservationTracking { _ = model.announcement } onChange: { observedDismissal.fire() }
        model.dismissAnnouncement(model.announcement!)
        expect(observedDismissal.fired && model.announcement == nil)
        let reopened = make()
        expect(!reopened.isEnabled("tarot") && reopened.announcement == nil)
        h.replies = [data("edited")]
        expect(await model.refresh(force: true))
        expect(model.announcement?.id == "edited")

        // Offline, malformed, oversized responses keep the last good config and do not poison disk.
        h.replies = [nil, Data("broken".utf8), Data(repeating: 65, count: 262_145)]
        for _ in 0..<3 {
            expect(!(await model.refresh(force: true)))
            expect(model.refreshFailed && model.announcement?.id == "edited")
        }
        expect(make().announcement?.id == "edited")

        // Accounts start from their own last known flags, never another reader's rollout.
        h.uid = "other"; model.reset(for: h.uid)
        expect(model.isEnabled("tarot") && model.announcement == nil)
        h.replies = [data("other")]
        expect(await model.refresh())
        h.uid = "reader"; model.reset(for: h.uid)
        expect(model.announcement?.id == "edited")

        // Coalesce a due refresh. A late response cannot replace the next account's config.
        h.delayed = true
        let first = Task { await model.refresh(force: true) }
        await wait { h.suspended.count == 1 }
        let second = Task { await model.refresh(force: true) }
        await Task.yield()
        expect(h.suspended.count == 1)
        h.uid = "other"; model.reset(for: h.uid)
        let next = Task { await model.refresh(force: true) }
        await wait { h.suspended.count == 2 }
        h.suspended[0].resume(returning: data("stale"))
        let firstResult = await first.value
        let secondResult = await second.value
        expect(!firstResult && !secondResult)
        expect(model.announcement?.id == "other" && model.isRefreshing)
        h.suspended[1].resume(returning: data("fresh-other"))
        expect(await next.value)
        expect(model.announcement?.id == "fresh-other" && !model.isRefreshing)
        h.uid = "reader"; model.reset(for: h.uid)
        expect(model.announcement?.id == "edited", "The stale response must not replace the original account's cache")

        h.delayed = false; h.replies = [data("maintenance"), data("open")]
        expect(await model.refresh(force: true))
        expect(model.current.maintenance)
        expect(await model.refresh(force: true))
        expect(!model.current.maintenance)
        h.instant = h.instant.addingTimeInterval(1800)
        h.replies = [data("interval")]
        expect(await model.refresh())
        h.instant = h.instant.addingTimeInterval(-3000)
        h.replies = [data("rollback")]
        expect(await model.refresh(), "Clock rollback must not suppress refresh indefinitely")

        model.clearAccount(uid: "other")
        expect(model.announcement?.id == "rollback", "Deleting a different account preserves the active configuration")
        h.uid = "other"
        expect(make().announcement == nil)
        h.uid = "reader"
        h.delayed = true
        let deleting = Task { await model.refresh(force: true) }
        await wait { h.suspended.count == 3 }
        model.clearAccount(uid: "reader")
        h.suspended[2].resume(returning: data("deleted-late"))
        expect(!(await deleting.value) && make().announcement == nil && model.announcement == nil,
               "A deleted account's late response must not recreate its cache")

        for raw in ["http://myorbitara.app", "javascript:alert(1)", "file:///etc/passwd", "https://user:pass@myorbitara.app", "https:garbage"] {
            expect(RemoteConfigSnapshot.webURL(raw) == nil)
        }
        expect(RemoteConfigSnapshot.webURL("https://myorbitara.app/privacy.html") != nil)
        print("Config checks passed: last-good cache, edition dismissal, observation, throttling, invalid data, coalescing, account races, maintenance recovery and link boundaries.")
    }
}
