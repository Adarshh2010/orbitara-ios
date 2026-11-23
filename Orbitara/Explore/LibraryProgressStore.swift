import Foundation
import Observation

nonisolated struct LibraryProgressSnapshot: Codable, Equatable, Sendable {
    var saved: Set<String> = []
    var completed: Set<String> = []
    var opened: [String: Int64] = [:]
    var lastOpened: String?
    var openOrder: [String]?

    var resumeID: String? {
        if let lastOpened, !completed.contains(lastOpened) { return lastOpened }
        if let next = openOrder?.first(where: { !completed.contains($0) }) { return next }
        return opened.filter { !completed.contains($0.key) }.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }.first?.key
    }
}

@MainActor protocol LibraryProgressPersistence {
    func load(owner: String) throws -> LibraryProgressSnapshot
    func save(_ value: LibraryProgressSnapshot, owner: String) throws
    func clear(owner: String) throws
}

/// A committed file is the source of truth. Failed writes never announce a save or completion.
@MainActor @Observable final class LibraryProgressStore {
    private(set) var owner = ""
    private var stored = LibraryProgressSnapshot()
    private(set) var loadFailed = false
    private(set) var writeFailed = false
    private let account: () -> String
    private let known: (String) -> Bool
    private let storage: any LibraryProgressPersistence
    init(storage: any LibraryProgressPersistence, account: @escaping () -> String, known: @escaping (String) -> Bool) {
        self.storage = storage; self.account = account; self.known = known
    }
    var value: LibraryProgressSnapshot {
        guard owner == account() else { return .init() }
        return LibraryProgressSnapshot(saved: stored.saved.filter(known), completed: stored.completed.filter(known),
            opened: stored.opened.filter { known($0.key) }, lastOpened: stored.lastOpened.flatMap { known($0) ? $0 : nil },
            openOrder: stored.openOrder?.filter(known))
    }
    func activate() {
        guard owner != account() else { return }
        owner = account(); stored = .init(); loadFailed = false; writeFailed = false
        reload()
    }
    func reload() {
        guard owner == account() else { activate(); return }
        do { stored = try storage.load(owner: owner); loadFailed = false; writeFailed = false }
        catch { loadFailed = true }
    }
    @discardableResult func open(_ id: String, day: Int64, owner expected: String) -> Bool {
        update(id, owner: expected) { next in
            let prior = next.openOrder ?? next.lastOpened.map { [$0] } ?? []
            next.openOrder = [id] + prior.filter { $0 != id }
            next.opened[id] = day
            next.lastOpened = id
        }
    }
    @discardableResult func toggleSaved(_ id: String, owner expected: String) -> Bool {
        update(id, owner: expected) { if $0.saved.contains(id) { $0.saved.remove(id) } else { $0.saved.insert(id) } }
    }
    @discardableResult func toggleCompleted(_ id: String, owner expected: String) -> Bool {
        update(id, owner: expected) { if $0.completed.contains(id) { $0.completed.remove(id) } else { $0.completed.insert(id) } }
    }
    private func update(_ id: String, owner expected: String, change: (inout LibraryProgressSnapshot) -> Void) -> Bool {
        guard expected == account(), known(id) else { return false }
        activate()
        guard !loadFailed else { return false }
        var next = stored; change(&next)
        if next == stored { return true }
        do { try storage.save(next, owner: expected); stored = next; writeFailed = false; return true }
        catch { writeFailed = true; return false }
    }
    func clear(uid: String) {
        try? storage.clear(owner: uid)
        if owner == uid { owner = ""; stored = .init(); loadFailed = false; writeFailed = false }
    }
}
