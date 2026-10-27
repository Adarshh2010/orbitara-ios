import CryptoKit
import Foundation
import Observation

/// Last good /app-config per Firebase identity. An offline/invalid reply never erases it.
@MainActor @Observable
final class RemoteConfigStore {
    private(set) var current = RemoteConfigSnapshot()
    private(set) var isRefreshing = false
    private(set) var refreshFailed = false
    private(set) var revision = 0
    private var owner = ""
    private var generation = UUID()
    private var lastAttempt: Date?
    private var request: Task<Bool, Never>?
    private let defaults: UserDefaults
    private let account: () -> String
    private let fetch: () async -> Data?
    private let decode: (Data) -> RemoteConfigSnapshot?
    private let now: () -> Date

    init(defaults: UserDefaults, account: @escaping () -> String,
         fetch: @escaping () async -> Data?, decode: @escaping (Data) -> RemoteConfigSnapshot?,
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults; self.account = account; self.fetch = fetch; self.decode = decode; self.now = now
        reset(for: account())
    }

    func isEnabled(_ key: String) -> Bool { current.isEnabled(key) }
    var announcement: RemoteConfigSnapshot.Announcement? {
        _ = revision // UserDefaults changes become observable through this revision.
        guard let announcement = current.announcement,
              !defaults.bool(forKey: dismissKey(announcement.id)) else { return nil }
        return announcement
    }

    func dismissAnnouncement(_ announcement: RemoteConfigSnapshot.Announcement) {
        defaults.set(true, forKey: dismissKey(announcement.id))
        revision += 1
    }

    func reset(for uid: String) {
        guard owner != uid else { return }
        generation = UUID()
        request?.cancel(); request = nil
        owner = uid
        current = defaults.data(forKey: cacheKey(uid)).flatMap(decode) ?? RemoteConfigSnapshot()
        lastAttempt = nil
        isRefreshing = false
        refreshFailed = false
        revision += 1
    }

    func clearAccount(uid: String) {
        defaults.removeObject(forKey: cacheKey(uid))
        if owner == uid {
            generation = UUID(); request?.cancel(); request = nil
            current = RemoteConfigSnapshot(); lastAttempt = nil
            isRefreshing = false; refreshFailed = false; revision += 1
        }
    }

    @discardableResult
    func refresh(force: Bool = false) async -> Bool {
        reset(for: account())
        if let request { return await request.value }
        if !force, let lastAttempt, (0..<1800).contains(now().timeIntervalSince(lastAttempt)) { return false }
        let uid = owner, epoch = generation
        lastAttempt = now()
        isRefreshing = true
        let task = Task { [self] in
            defer {
                if generation == epoch { isRefreshing = false; request = nil }
            }
            let data = await fetch()
            guard !Task.isCancelled, uid == account(), generation == epoch else { return false }
            guard let data, data.count <= 262_144, let snapshot = decode(data) else {
                refreshFailed = true
                return false
            }
            current = snapshot
            defaults.set(data, forKey: cacheKey(uid))
            refreshFailed = false
            revision += 1
            return true
        }
        request = task
        return await task.value
    }

    private func cacheKey(_ uid: String) -> String { "orbitara.config.v1." + digest(uid) }
    private func dismissKey(_ id: String) -> String { "orbitara.announcement.dismissed." + digest(id) }
    private func digest(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
}
