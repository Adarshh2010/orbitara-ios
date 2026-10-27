import Foundation

private func snapshot(_ template: SkyLiveSnapshot, target: String, input: SkyLiveInput, now: Date, end: Date) -> SkyLiveSnapshot {
    SkyLiveSnapshot(version: 1, target: target, kind: target == "moon" ? "moon" : "event", title: template.title, detail: template.detail,
        status: template.status, symbol: template.symbol, capturedAt: SkyLiveSnapshot.milliseconds(now),
        validUntil: SkyLiveSnapshot.milliseconds(min(now + 3600, end)), endsAt: SkyLiveSnapshot.milliseconds(end), zoneId: input.zoneId,
        percent: target == "moon" ? template.percent : nil, waxing: target == "moon" ? template.waxing : nil,
        momentAt: nil, momentLabel: nil, secondaryAt: nil, secondaryLabel: nil, dateOnly: false)
}
private actor Calculator {
    let template: SkyLiveSnapshot
    var hold = false, missing = false
    var count = 0
    var held: [(CheckedContinuation<SkyLiveSnapshot?, Never>, SkyLiveSnapshot)] = []
    init(_ template: SkyLiveSnapshot) { self.template = template }
    func suspend() { hold = true }
    func release() { hold = false; let work = held; held = []; for (continuation, result) in work { continuation.resume(returning: result) } }
    func setMissing(_ value: Bool) { missing = value }
    func prepare(_ target: String, _ input: SkyLiveInput, _ now: Date, _ end: Date) async -> SkyLiveSnapshot? {
        count += 1
        if missing { return nil }
        let result = snapshot(template, target: target, input: input, now: now, end: end)
        if hold { return await withCheckedContinuation { held.append(($0, result)) } }
        return result
    }
    var pending: Bool { !held.isEmpty }
}
@MainActor private final class ActivityHarness: SkyActivityClient {
    var uid = "reader-A", input = SkyLiveInput(latitude: 28.6, longitude: 77.2, zoneId: "Asia/Kolkata")
    var date: Date
    var authorized = true, foreground = true, fail = false
    var active: [SkyActivityRecord] = [], requested = 0, updated: [String] = [], ended: [String] = []
    init(_ date: Date) { self.date = date }
    func records() -> [SkyActivityRecord] { active }
    func request(ownerTag: String, snapshot: SkyLiveSnapshot, startedAt: Date) throws -> SkyActivityRecord {
        if fail { throw CocoaError(.featureUnsupported) }
        requested += 1
        let record = SkyActivityRecord(id: "fake-\(requested)", ownerTag: ownerTag, target: snapshot.target, startedAt: startedAt, endsAt: snapshot.endDate, snapshot: snapshot)
        active.append(record); return record
    }
    func update(id: String, snapshot: SkyLiveSnapshot) async {
        updated.append(id)
        if let index = active.firstIndex(where: { $0.id == id }) {
            let old = active[index]
            active[index] = SkyActivityRecord(id: id, ownerTag: old.ownerTag, target: old.target, startedAt: old.startedAt, endsAt: old.endsAt, snapshot: snapshot)
        }
    }
    func end(id: String) async { ended.append(id); active.removeAll { $0.id == id } }
}

@main enum SkyLiveChecks {
    static func expect(_ condition: Bool, _ message: String) { precondition(condition, message) }
    @MainActor private static func wait(_ condition: () async -> Bool) async throws {
        for _ in 0..<1000 { if await condition() { return }; try await Task.sleep(for: .milliseconds(2)) }
        preconditionFailure("Live Activity check did not settle")
    }
    @MainActor static func main() async throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        var fixtures: [SkyLiveSnapshot] = []
        for file in ["moon", "moments", "windows", "catalogue"] {
            fixtures += try JSONDecoder().decode([SkyLiveSnapshot].self, from: Data(contentsOf: folder.appendingPathComponent(file + ".json")))
        }
        expect(fixtures.count > 80, "Missing shared/catalogue fixtures")
        for item in fixtures {
            expect(item.reusable(target: item.target, now: item.capturedDate, limit: item.endDate), "Shared snapshot failed native bounds: \(item.target)")
            expect(!item.reusable(target: "different", now: item.capturedDate, limit: item.endDate), "Wrong target")
            expect(!item.reusable(target: item.target, now: item.endDate, limit: item.endDate), "Expired payload")
            let attributes = SkyActivityAttributes(ownerTag: String(repeating: "a", count: 64), target: item.target, startedAt: item.capturedDate, endsAt: item.endDate)
            let data = try JSONEncoder().encode(item), attributeData = try JSONEncoder().encode(attributes)
            expect(data.count + attributeData.count < 4096, "Oversized ActivityKit payload")
            let json = String(decoding: data + attributeData, as: UTF8.self)
            for key in ["latitude", "longitude", "email", "userName", "question", "journal", "birthDate"] { expect(!json.contains("\"\(key)\""), "Private field in shared activity") }
            expect(item.url.scheme == "orbitara", "Unsafe destination")
            expect(AppLink.parse(item.url) == (item.target == "moon" ? .moon : .skyEvent(item.target)), "Activity link did not round trip")
        }
        let template = fixtures[0], harness = ActivityHarness(template.capturedDate), calc = Calculator(template)
        let store = SkyLiveStore(client: harness, account: { harness.uid }, input: { harness.input }, now: { harness.date }, prepare: { await calc.prepare($0, $1, $2, $3) })
        await store.reconcile(); expect(harness.requested == 0, "Opening the app started an activity")
        harness.authorized = false; await store.start("moon", expectedAccount: harness.uid)
        expect(harness.requested == 0 && store.message?.contains("Settings") == true, "Authorization gate")
        harness.authorized = true; harness.foreground = false; await store.start("moon", expectedAccount: harness.uid)
        expect(harness.requested == 0, "Background start")
        harness.foreground = true; await store.start("moon", expectedAccount: "old-reader")
        expect(harness.requested == 0, "Stale account button")
        await store.start("moon", expectedAccount: harness.uid); await store.start("moon", expectedAccount: harness.uid)
        expect(harness.requested == 1 && store.isFollowing("moon"), "Duplicate start")
        expect(harness.active[0].ownerTag != harness.uid && harness.active[0].ownerTag.count == 64, "Raw UID in attributes")
        await store.start("full_2026-10-26", expectedAccount: harness.uid)
        await store.start("rx_mercury_2026-10-24", expectedAccount: harness.uid)
        expect(harness.requested == 2 && harness.active.count == 2, "Two-activity cap")
        await store.stop("moon", expectedAccount: harness.uid)
        expect(!store.isFollowing("moon") && harness.active.count == 1, "Explicit stop")
        harness.active = []; store.sync(); await store.reconcile()
        expect(harness.requested == 2 && store.entries.isEmpty, "OS dismissal caused an automatic restart")

        await calc.suspend()
        let switched = Task { await store.start("moon", expectedAccount: harness.uid) }
        try await wait { await calc.pending }
        harness.uid = "reader-B"; store.sync(); await calc.release(); await switched.value
        expect(harness.requested == 2 && store.entries.isEmpty, "Old account created a late activity")
        await calc.suspend()
        let edited = Task { await store.start("moon", expectedAccount: harness.uid) }
        try await wait { await calc.pending }
        harness.input = SkyLiveInput(latitude: nil, longitude: nil, zoneId: "UTC")
        store.sync(); await calc.release(); await edited.value
        expect(harness.requested == 2, "Old location/time zone was published after editing")
        await calc.suspend()
        let cleared = Task { await store.start("moon", expectedAccount: harness.uid) }
        try await wait { await calc.pending }
        store.clear(owner: harness.uid); await calc.release(); await cleared.value
        expect(harness.requested == 2, "Logout cleanup was undone by a late calculation")
        await calc.suspend()
        let cancelled = Task { await store.start("moon", expectedAccount: harness.uid) }
        try await wait { await calc.pending }
        cancelled.cancel(); await calc.release(); await cancelled.value
        expect(harness.requested == 2, "Cancelled start was published")

        await store.start("moon", expectedAccount: harness.uid)
        expect(harness.requested == 3, "Could not retry cleanly")
        let oldID = harness.active[0].id
        await store.reconcile()
        expect(harness.requested == 3 && harness.updated.contains(oldID), "Refresh created a duplicate activity")
        harness.input = SkyLiveInput(latitude: 0, longitude: 0, zoneId: "Europe/London")
        await store.reconcile()
        expect(harness.active.first?.snapshot.zoneId == "Europe/London", "Foreground refresh ignored the new clock")
        store.clear(owner: "reader-A"); await Task.yield()
        expect(harness.active.count == 1, "Another account's cleanup stopped current activity")
        store.clear(owner: harness.uid)
        let replacement = SkyActivityRecord(id: "new-session", ownerTag: SkyLiveStore.ownerTag(harness.uid), target: "moon", startedAt: harness.date,
            endsAt: harness.date + 3600, snapshot: snapshot(template, target: "moon", input: harness.input, now: harness.date, end: harness.date + 3600))
        harness.active.append(replacement)
        try await wait { harness.ended.contains(oldID) }
        expect(harness.active.contains { $0.id == "new-session" }, "Delayed cleanup stopped a newly created activity")
        harness.authorized = false; store.sync()
        try await wait { harness.active.isEmpty }
        expect(store.entries.isEmpty && harness.requested == 3, "Permission revocation did not clean up")
        harness.authorized = true
        harness.fail = true; await store.start("moon", expectedAccount: harness.uid)
        expect(store.message?.contains("try again") == true && !store.isWorking("moon"), "SDK failure/retry state")
        harness.fail = false; await store.start("moon", expectedAccount: harness.uid)
        harness.date += 9 * 3600; store.sync()
        try await wait { harness.active.isEmpty }
        let requestsBefore = harness.requested; await store.reconcile()
        expect(harness.requested == requestsBefore, "Expired watch restarted itself")
        await calc.setMissing(true); await store.start("missing-event", expectedAccount: harness.uid)
        expect(harness.requested == requestsBefore && store.message != nil, "Unavailable event became an activity")
        print("Live Activity checks passed: \(fixtures.count) real shared payloads, size/privacy bounds, explicit starts, limits, refresh, cancellation, account/location/cleanup races and OS lifecycle")
    }
}
