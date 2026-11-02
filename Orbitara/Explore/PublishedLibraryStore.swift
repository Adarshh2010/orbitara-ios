import Foundation
import Observation

nonisolated struct PublishedLibrarySnapshot: Codable, Equatable, Sendable {
    let raw: String
    let fetchedAt: Date
}
nonisolated enum LibraryFeedApplication { case invalid, unchanged, changed }

@MainActor protocol PublishedLibraryPersistence {
    func load() throws -> PublishedLibrarySnapshot?
    func save(_ snapshot: PublishedLibrarySnapshot) throws
}

/// Public editorial content is independent of reader accounts; only valid snapshots replace it.
@MainActor @Observable final class PublishedLibraryStore {
    private(set) var revision = 0
    private(set) var isRefreshing = false
    private var loaded = false
    private var lastAttempt: Date?
    private var generation = UUID()
    private let cache: any PublishedLibraryPersistence
    private let fetch: () async -> String?
    private let apply: (String) -> LibraryFeedApplication
    init(cache: any PublishedLibraryPersistence, fetch: @escaping () async -> String?, apply: @escaping (String) -> LibraryFeedApplication) {
        self.cache = cache; self.fetch = fetch; self.apply = apply
    }
    func refresh(force: Bool = false, now: Date = .now) async {
        guard !Task.isCancelled else { return }
        if !loaded {
            loaded = true
            if let saved = try? cache.load(), applyValid(saved.raw) {
                if saved.fetchedAt <= now { lastAttempt = saved.fetchedAt }
            }
        }
        guard !isRefreshing else { return }
        if !force, let lastAttempt, (0..<300).contains(now.timeIntervalSince(lastAttempt)) { return }
        let ticket = UUID(); generation = ticket; lastAttempt = now; isRefreshing = true
        defer { if generation == ticket { isRefreshing = false } }
        guard let raw = await fetch(), generation == ticket, !Task.isCancelled, applyValid(raw) else { return }
        try? cache.save(PublishedLibrarySnapshot(raw: raw, fetchedAt: now))
    }
    func cancel() {
        if isRefreshing { lastAttempt = nil }
        generation = UUID(); isRefreshing = false
    }
    private func applyValid(_ raw: String) -> Bool {
        switch apply(raw) {
        case .invalid: return false
        case .unchanged: return true
        case .changed: revision += 1; return true
        }
    }
}
