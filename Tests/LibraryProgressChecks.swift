import Foundation
import CryptoKit

@MainActor private final class Harness: LibraryProgressPersistence {
    var values: [String: LibraryProgressSnapshot] = [:]
    var failsLoad = false, failsSave = false
    func load(owner: String) throws -> LibraryProgressSnapshot {
        if failsLoad { throw CocoaError(.fileReadNoPermission) }; return values[owner] ?? .init()
    }
    func save(_ value: LibraryProgressSnapshot, owner: String) throws {
        if failsSave { throw CocoaError(.fileWriteNoPermission) }; values[owner] = value
    }
    func clear(owner: String) throws { values.removeValue(forKey: owner) }
}

@main enum LibraryProgressChecks {
    @MainActor static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("library-check-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        var uid = "fixture-A", known: Set<String> = ["planet_moon", "practice_evening", "editorial_example"]
        let storage = LibraryProgressStorage(directory: directory)
        func make() -> LibraryProgressStore { LibraryProgressStore(storage: storage, account: { uid }, known: { known.contains($0) }) }
        let store = make(); store.activate()
        precondition(store.value == .init())
        precondition(store.open("planet_moon", day: 20758, owner: uid))
        precondition(store.value.lastOpened == "planet_moon" && store.value.completed.isEmpty)
        precondition(store.toggleSaved("planet_moon", owner: uid))
        precondition(store.toggleCompleted("practice_evening", owner: uid))
        let restored = make(); restored.activate()
        precondition(restored.value == store.value)
        precondition(restored.value.saved == ["planet_moon"] && restored.value.completed == ["practice_evening"])
        precondition(!store.toggleSaved("unknown", owner: uid))
        precondition(store.toggleSaved("editorial_example", owner: uid))
        known.remove("editorial_example")
        precondition(!store.value.saved.contains("editorial_example"))
        known.insert("editorial_example")
        precondition(store.value.saved.contains("editorial_example"), "A removed/re-published read must not destroy its local bookmark")
        precondition(store.open("editorial_example", day: 20758, owner: uid))
        precondition(store.value.resumeID == "editorial_example")
        precondition(store.toggleCompleted("editorial_example", owner: uid))
        let continued = make(); continued.activate()
        precondition(continued.value.resumeID == "planet_moon", "Finishing a read should reveal the previous unfinished read")
        let legacy = try JSONDecoder().decode(LibraryProgressSnapshot.self, from: Data(
            #"{"saved":[],"completed":["editorial_example"],"opened":{"editorial_example":20758,"planet_moon":20757},"lastOpened":"editorial_example"}"#.utf8))
        precondition(legacy.resumeID == "planet_moon")

        uid = "fixture-B"
        precondition(store.value == .init(), "Account changes hide old state synchronously")
        precondition(!store.toggleCompleted("planet_moon", owner: "fixture-A"))
        store.activate(); precondition(store.value == .init())
        precondition(store.toggleSaved("practice_evening", owner: uid))
        store.clear(uid: "fixture-A")
        precondition(store.value.saved == ["practice_evening"])
        let clearedA = try storage.load(owner: "fixture-A"); precondition(clearedA == .init())
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        precondition(files.count == 1 && files.allSatisfy { !$0.lastPathComponent.contains("fixture") })
        let file = files[0], original = try Data(contentsOf: file)
        try Data("corrupt".utf8).write(to: file)
        store.reload(); precondition(store.loadFailed)
        precondition(!store.toggleSaved("planet_moon", owner: uid))
        let corrupted = try Data(contentsOf: file)
        precondition(corrupted == Data("corrupt".utf8), "Failure must preserve the damaged file for recovery")
        try original.write(to: file); store.reload(); precondition(!store.loadFailed)
        var envelope = try JSONSerialization.jsonObject(with: original) as! [String: Any]
        envelope["owner"] = "fixture-C"
        try JSONSerialization.data(withJSONObject: envelope).write(to: file)
        do { _ = try storage.load(owner: uid); preconditionFailure("Wrong owner accepted") } catch {}
        envelope["owner"] = uid; envelope["schema"] = 99
        try JSONSerialization.data(withJSONObject: envelope).write(to: file)
        do { _ = try storage.load(owner: uid); preconditionFailure("Future schema accepted") } catch {}
        try Data(repeating: 0, count: 2_000_001).write(to: file)
        do { _ = try storage.load(owner: uid); preconditionFailure("Oversized file accepted") } catch {}
        try original.write(to: file)
        var invalid = LibraryProgressSnapshot(); invalid.opened["planet_moon"] = Int64.min
        do { try storage.save(invalid, owner: uid); preconditionFailure("Invalid day accepted") } catch {}
        let kept = try Data(contentsOf: file); precondition(kept == original)

        let h = Harness(), failure = LibraryProgressStore(storage: h, account: { uid }, known: { known.contains($0) })
        failure.activate(); h.failsSave = true
        precondition(!failure.toggleSaved("planet_moon", owner: uid) && failure.writeFailed && failure.value.saved.isEmpty)
        h.failsSave = false
        precondition(failure.toggleSaved("planet_moon", owner: uid) && !failure.writeFailed)
        h.failsLoad = true; failure.reload()
        precondition(failure.loadFailed && !failure.toggleCompleted("planet_moon", owner: uid))
        h.failsLoad = false; failure.reload()
        precondition(failure.toggleCompleted("planet_moon", owner: uid))
        failure.clear(uid: uid)
        precondition(failure.value == .init() && h.values[uid] == nil)
        print("Library progress checks passed: real protected-envelope persistence, explicit completion, relaunch, account guards, deletion isolation, hidden/re-published ids, corrupt/oversized/wrong-owner/schema preservation, write failure and retry. Temporary files and fake accounts only.")
    }
}
