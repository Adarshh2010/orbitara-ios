import Foundation

/// Serializes token lookups/revocation and persists only the need to revoke, never the token.
@MainActor final class PushTokenLifecycle {
    private struct Lookup { let id: UUID; let task: Task<String?, Never> }
    private struct Deletion { let id: UUID; let task: Task<Bool, Never> }
    private let persist: (Bool) -> Void
    private let automatic: (Bool) -> Void
    private let lookup: () async -> String?
    private let delete: () async -> Bool
    private var lookupJob: Lookup?
    private var deletionJob: Deletion?
    private var started = false
    private var automaticallyEnabled = false
    private(set) var requiresRevocation: Bool

    init(pending: Bool, persist: @escaping (Bool) -> Void, automatic: @escaping (Bool) -> Void,
         lookup: @escaping () async -> String?, delete: @escaping () async -> Bool) {
        requiresRevocation = pending; self.persist = persist; self.automatic = automatic
        self.lookup = lookup; self.delete = delete
    }

    func start() {
        guard !started else { return }
        started = true
        automatic(false)
    }

    func pause() {
        start()
        guard automaticallyEnabled else { return }
        automaticallyEnabled = false
        automatic(false)
    }

    func activate() {
        start()
        guard !requiresRevocation, !automaticallyEnabled else { return }
        automaticallyEnabled = true
        automatic(true)
    }

    func revoke(immediately: Bool = true) {
        requiresRevocation = true
        persist(true)
        start(); pause()
        if immediately { Task { _ = await self.prepare() } }
    }

    /// Failure leaves the durable barrier closed. A later foreground/permission action can retry.
    func prepare() async -> Bool {
        start()
        guard requiresRevocation else { return true }
        let job: Deletion
        if let current = deletionJob { job = current }
        else {
            let previousLookup = lookupJob?.task
            let task = Task { @MainActor in
                if let previousLookup { _ = await previousLookup.value }
                return await self.delete()
            }
            job = Deletion(id: UUID(), task: task)
            deletionJob = job
        }
        let succeeded = await job.task.value
        if deletionJob?.id == job.id {
            deletionJob = nil
            if succeeded {
                requiresRevocation = false
                persist(false)
            }
        }
        return !requiresRevocation
    }

    func token() async -> String? {
        guard !requiresRevocation else { return nil }
        let job: Lookup
        if let current = lookupJob { job = current }
        else {
            job = Lookup(id: UUID(), task: Task { @MainActor in await self.lookup() })
            lookupJob = job
        }
        let value = await job.task.value
        if lookupJob?.id == job.id { lookupJob = nil }
        return requiresRevocation ? nil : value
    }
}
