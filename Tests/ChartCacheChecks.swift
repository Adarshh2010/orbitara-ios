import Foundation
import Observation

private struct CacheFixture: Decodable { let input: ChartBirthInput; let snapshot: ChartSnapshot }
@MainActor private final class CacheOwner { var uid = "reader-A"; var observed = false }
private actor Calculation {
    let snapshot: ChartSnapshot
    var count = 0
    var suspended = false
    var waiting: [CheckedContinuation<ChartSnapshot?, Never>] = []
    init(_ snapshot: ChartSnapshot) { self.snapshot = snapshot }
    func hold() { suspended = true }
    func run(_ input: ChartBirthInput) async -> ChartSnapshot? {
        count += 1
        if suspended { return await withCheckedContinuation { waiting.append($0) } }
        return snapshot
    }
    func release() { suspended = false; let tasks = waiting; waiting = []; tasks.forEach { $0.resume(returning: snapshot) } }
    var hasWaiter: Bool { !waiting.isEmpty }
}

@main enum ChartCacheChecks {
    static func expect(_ condition: Bool, _ reason: String) { precondition(condition, reason) }
    static func key(_ input: ChartBirthInput) -> String? {
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(input)).map(ChartCacheStorage.digest)
    }
    @MainActor static func wait(_ condition: () async -> Bool) async throws {
        for _ in 0..<1000 { if await condition() { return }; try await Task.sleep(for: .milliseconds(2)) }
        preconditionFailure("Cache work did not settle")
    }
    @MainActor private static func make(_ owner: CacheOwner, _ storage: ChartCacheStorage, _ calc: Calculation,
        revision: String = "one", valid: Bool = true, enabled: Bool = true) -> ChartCache {
        ChartCache(account: { owner.uid }, storage: storage, key: { input in
            guard enabled, let raw = key(input) else { return nil }
            return ChartCacheStorage.digest(Data((revision + raw).utf8))
        }, validate: { _, _ in valid }, calculate: { await calc.run($0) })
    }
    @MainActor static func main() async throws {
        let fixtures = try JSONDecoder().decode([CacheFixture].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        expect(fixtures.count == 7 && fixtures[0].snapshot.hasHouses && fixtures[2].snapshot.moon == nil, "Shared cache fixtures")
        let input = fixtures[0].input, snapshot = fixtures[0].snapshot
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = ChartCacheStorage(directory: root)
        let owner = CacheOwner(), calc = Calculation(snapshot)
        let cache = make(owner, storage, calc)
        expect(cache.current(input, owner: owner.uid) == nil, "Lookup calculated a chart before loading")
        withObservationTracking {
            _ = cache.current(input, owner: owner.uid)
        } onChange: {
            Task { @MainActor in owner.observed = true }
        }
        expect(await cache.load(input, owner: owner.uid) == snapshot, "Cold calculation")
        try await wait { owner.observed }
        expect(cache.current(input, owner: owner.uid) == snapshot, "Calculated chart was not visible to other screens")
        expect(await cache.load(input, owner: owner.uid) == snapshot, "Warm memory")
        expect(await calc.count == 1, "Warm memory recalculated")
        let restart = make(owner, storage, calc)
        expect(await restart.load(input, owner: owner.uid) == snapshot, "Disk relaunch")
        expect(await calc.count == 1, "Warm disk recalculated")
        let variant = ChartBirthInput(name: "Changed", year: input.year, month: input.month, day: input.day,
            time: input.time, zone: input.zone, latitude: input.latitude, longitude: input.longitude)
        expect(cache.current(variant, owner: owner.uid) == nil, "An edited profile exposed the old chart")
        expect(await restart.load(variant, owner: owner.uid) == snapshot, "New profile calculation")
        expect(await calc.count == 2, "Changed profile did not miss cache")
        let updated = make(owner, storage, calc, revision: "two")
        expect(await updated.load(input, owner: owner.uid) == snapshot, "New engine calculation")
        expect(await calc.count == 3, "Changed revision did not miss cache")
        owner.uid = "reader-B"
        expect(cache.current(input, owner: "reader-A") == nil && cache.current(input, owner: owner.uid) == nil,
               "Lookup crossed account boundaries")
        expect(await cache.load(input, owner: "reader-A") == nil, "Old UID is not allowed")
        expect(await cache.load(input, owner: owner.uid) == snapshot, "New UID calculation")
        expect(await calc.count == 4, "UID isolation")
        cache.clear(owner: "reader-A")
        expect(await make(owner, storage, calc).load(input, owner: owner.uid) == snapshot, "Clearing A erased B")
        expect(await calc.count == 4, "Other UID disk remains")
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        expect(names.allSatisfy { $0.count == 64 && $0.allSatisfy(\.isHexDigit) }, "UID leaked in file path")

        // Storage validates its envelope before exposing any personal chart.
        let testKey = String(repeating: "a", count: 64)
        try storage.save(snapshot, owner: owner.uid, key: testKey)
        expect(try storage.read(owner: owner.uid, key: testKey) == snapshot, "Storage round trip")
        let file = root.appendingPathComponent(ChartCacheStorage.digest(Data(owner.uid.utf8))).appendingPathComponent(testKey + ".json")
        var envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        envelope["owner"] = "reader-A"
        try JSONSerialization.data(withJSONObject: envelope).write(to: file)
        do { _ = try storage.read(owner: owner.uid, key: testKey); preconditionFailure("Wrong-owner envelope accepted") } catch {}
        try Data(repeating: 0, count: 4_000_001).write(to: file)
        do { _ = try storage.read(owner: owner.uid, key: testKey); preconditionFailure("Oversized cache accepted") } catch {}
        do { try storage.save(snapshot, owner: owner.uid, key: "../escape"); preconditionFailure("Unsafe file key") } catch {}

        // Invalid disk is replaced by fresh content; invalid fresh positions are never retained.
        let expectedKey = ChartCacheStorage.digest(Data(("one" + key(input)!).utf8))
        let bFile = file.deletingLastPathComponent().appendingPathComponent(expectedKey + ".json")
        try Data("broken-json".utf8).write(to: bFile)
        expect(await make(owner, storage, calc).load(input, owner: owner.uid) == snapshot, "Corrupt cache did not recover")
        expect(try storage.read(owner: owner.uid, key: expectedKey) == snapshot, "Recovered chart not stored")
        let invalid = make(owner, storage, calc, valid: false)
        expect(await invalid.load(input, owner: owner.uid) == nil, "Invalid fresh chart accepted")
        expect(try storage.read(owner: owner.uid, key: expectedKey) == nil, "Invalid cache not removed")

        // One worker serves concurrent readers. Cancelling one caller leaves the other intact.
        let pending = Calculation(snapshot); await pending.hold()
        let concurrent = make(owner, storage, pending, revision: "concurrent")
        let first = Task { await concurrent.load(input, owner: owner.uid) }
        try await wait { await pending.hasWaiter }
        let second = Task { await concurrent.load(input, owner: owner.uid) }
        try await Task.sleep(for: .milliseconds(20))
        expect(await pending.count == 1, "Concurrent calculations were duplicated")
        first.cancel(); await pending.release()
        expect(await first.value == nil, "Cancelled caller published")
        expect(await second.value == snapshot, "Other caller lost shared result")

        // Clearing an account while its worker is held cannot recreate deleted files, even if
        // that same account signs in again before the old worker finishes.
        let held = Calculation(snapshot); await held.hold()
        let guarded = make(owner, storage, held, revision: "held")
        let old = Task { await guarded.load(input, owner: owner.uid) }
        try await wait { await held.hasWaiter }
        guarded.clear(owner: owner.uid)
        await held.release()
        expect(await old.value == nil, "Cleared account published late result")
        expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path), "Cleared cache was resurrected")
        expect(await guarded.load(input, owner: owner.uid) == snapshot, "New epoch cannot load")
        expect(await held.count == 2, "Cleared epoch reused stale memory")

        let switchCalc = Calculation(snapshot); await switchCalc.hold()
        let switching = make(owner, storage, switchCalc, revision: "switch")
        let switched = Task { await switching.load(input, owner: owner.uid) }
        try await wait { await switchCalc.hasWaiter }
        owner.uid = "reader-C"; await switchCalc.release()
        expect(await switched.value == nil, "Switched UID published late result")

        // Unwritable storage and unavailable revision must still permit a fresh chart.
        let blockedRoot = root.appendingPathComponent("ordinary-file")
        try Data().write(to: blockedRoot)
        let unwritable = make(owner, ChartCacheStorage(directory: blockedRoot), calc)
        expect(await unwritable.load(input, owner: owner.uid) == snapshot, "IO failure hid fresh chart")
        let disabled = make(owner, storage, calc, enabled: false)
        expect(disabled.current(input, owner: owner.uid) == nil, "An unversioned chart was reused")
        let before = await calc.count
        expect(await disabled.load(input, owner: owner.uid) == snapshot, "No revision disabled fresh chart")
        expect(await disabled.load(input, owner: owner.uid) == snapshot, "No revision second fresh chart")
        expect(await calc.count == before + 2, "Missing revision reused a cache")
        print("Chart cache: shared fixtures, disk/memory, invalidation, isolation, concurrency and deletion checks passed")
    }
}
