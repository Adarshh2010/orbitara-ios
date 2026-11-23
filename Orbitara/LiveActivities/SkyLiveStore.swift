import CryptoKit
import Foundation
import Observation

nonisolated struct SkyActivityRecord: Equatable, Sendable, Identifiable {
    let id: String
    let ownerTag: String
    let target: String
    let startedAt: Date
    let endsAt: Date
    let snapshot: SkyLiveSnapshot
}
@MainActor protocol SkyActivityClient {
    var authorized: Bool { get }
    var foreground: Bool { get }
    func records() -> [SkyActivityRecord]
    func request(ownerTag: String, snapshot: SkyLiveSnapshot, startedAt: Date) throws -> SkyActivityRecord
    func update(id: String, snapshot: SkyLiveSnapshot) async
    func end(id: String) async
}

/// Opening a page never starts an activity. Restored activities can only be refreshed or ended.
@MainActor @Observable final class SkyLiveStore {
    private(set) var entries: [SkyActivityRecord] = []
    private(set) var message: String?
    private(set) var messageTarget: String?
    private(set) var authorized = false
    private var jobs: [String: UUID] = [:]
    @ObservationIgnored private let client: any SkyActivityClient
    @ObservationIgnored private let account: () -> String
    @ObservationIgnored private let input: () -> SkyLiveInput
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let prepare: @Sendable (String, SkyLiveInput, Date, Date) async -> SkyLiveSnapshot?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var owner = ""
    @ObservationIgnored private var context: SkyLiveInput?
    @ObservationIgnored private var retiring: Set<String> = []
    // These locks survive account/input generations and cover the SDK await as well as calculation.
    @ObservationIgnored private var refreshLocks: Set<String> = []
    @ObservationIgnored private var refreshWaiters: [String: [CheckedContinuation<Void, Never>]] = [:]
    init(client: any SkyActivityClient, account: @escaping () -> String, input: @escaping () -> SkyLiveInput,
         now: @escaping () -> Date = Date.init,
         prepare: @escaping @Sendable (String, SkyLiveInput, Date, Date) async -> SkyLiveSnapshot?) {
        self.client = client; self.account = account; self.input = input; self.now = now; self.prepare = prepare
    }
    static func ownerTag(_ owner: String) -> String {
        SHA256.hash(data: Data(("Orbitara sky activity v1|" + owner).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func isWorking(_ target: String) -> Bool { jobs[target] != nil }
    func isFollowing(_ target: String) -> Bool { entries.contains { $0.target == target && $0.ownerTag == Self.ownerTag(account()) && $0.endsAt > now() } }
    func sync(authorization observedAuthorization: Bool? = nil) {
        let uid = account(), current = input()
        // Preserve a queued revocation even if the system property is already enabled again.
        let enabled = client.authorized && observedAuthorization != false
        if owner != uid || context != current || authorized != enabled {
            generation = UUID(); jobs = [:]; owner = uid; context = current; message = nil; messageTarget = nil
        }
        authorized = enabled
        let tag = Self.ownerTag(uid), records = client.records()
        retiring.formIntersection(Set(records.map(\.id)))
        let expired = records.filter { !authorized || $0.ownerTag != tag || $0.endsAt <= now() }
        let ids = markRetiring(expired.map(\.id))
        entries = records.filter { authorized && $0.ownerTag == tag && $0.endsAt > now() && !retiring.contains($0.id) }
        if !ids.isEmpty {
            let client = client
            Task { for id in ids { await client.end(id: id) } }
        }
    }
    func start(_ target: String, expectedAccount: String) async {
        guard expectedAccount == account() else { return }
        sync()
        guard !isFollowing(target), jobs[target] == nil else { return }
        message = nil; messageTarget = target
        guard client.foreground else { message = "Open Orbitara to start a Live Activity."; return }
        guard authorized else { message = "Live Activities are turned off for Orbitara. You can allow them in Settings."; return }
        guard SkyLiveSnapshot.validTarget(target) else { return }
        let occupied = Set(entries.map(\.target)).union(jobs.keys).count
        guard occupied < 2 else { message = "You can follow two sky updates at a time. Stop one to follow another."; return }
        let ticket = UUID(), epoch = generation, uid = owner, capturedInput = input(), time = now()
        jobs[target] = ticket; message = nil
        defer { if jobs[target] == ticket { jobs.removeValue(forKey: target) } }
        let snapshot = await prepare(target, capturedInput, time, time.addingTimeInterval(8 * 3600))
        guard epoch == generation, uid == account(), capturedInput == input(), client.foreground, !Task.isCancelled else { return }
        guard let snapshot, snapshot.reusable(target: target, now: now(), limit: time.addingTimeInterval(8 * 3600)) else {
            message = target == "moon" ? "Couldn't prepare the Moon update. Please try again." : "Live updates are available near the event, while its sky window is still open."
            return
        }
        let tag = Self.ownerTag(uid)
        let current = client.records().filter { $0.ownerTag == tag && $0.endsAt > now() && !retiring.contains($0.id) }
        guard current.count < 2, !current.contains(where: { $0.target == target }), client.authorized else { sync(); return }
        do {
            _ = try client.request(ownerTag: tag, snapshot: snapshot, startedAt: now())
            sync()
        } catch { message = "Couldn't start the Live Activity. Please try again." }
    }
    func stop(_ target: String, expectedAccount: String) async {
        guard expectedAccount == account() else { return }
        sync()
        guard jobs[target] == nil else { return }
        let uid = owner, epoch = generation, ticket = UUID(), tag = Self.ownerTag(uid)
        let ids = markRetiring(client.records().filter { $0.ownerTag == tag && $0.target == target }.map(\.id))
        jobs[target] = ticket
        defer { if jobs[target] == ticket { jobs.removeValue(forKey: target) } }
        for id in ids { await client.end(id: id) }
        guard epoch == generation, uid == account() else { return }
        sync(); message = nil; messageTarget = nil
    }
    func clear(owner uid: String) {
        let tag = Self.ownerTag(uid), ids = markRetiring(client.records().filter { $0.ownerTag == tag }.map(\.id)), client = client
        if owner == uid { generation = UUID(); jobs = [:]; entries = []; message = nil; messageTarget = nil }
        Task { for id in ids { await client.end(id: id) } }
    }
    func reconcile() async {
        sync()
        guard client.foreground, !Task.isCancelled else { return }
        let uid = owner, epoch = generation, current = input()
        for item in entries {
            guard epoch == generation, uid == account(), !Task.isCancelled else { return }
            await refresh(item, owner: uid, epoch: epoch, input: current)
        }
        sync()
    }

    private func refresh(_ item: SkyActivityRecord, owner uid: String, epoch: UUID, input current: SkyLiveInput) async {
        await acquireRefresh(item.id)
        defer { releaseRefresh(item.id) }
        guard canRefresh(item, owner: uid, epoch: epoch, input: current), jobs[item.target] == nil else { return }
        let ticket = UUID(); jobs[item.target] = ticket
        defer { if jobs[item.target] == ticket { jobs.removeValue(forKey: item.target) } }
        let snapshot = await prepare(item.target, current, now(), item.endsAt)
        guard canRefresh(item, owner: uid, epoch: epoch, input: current) else { return }
        if let snapshot, snapshot.reusable(target: item.target, now: now(), limit: item.endsAt) {
            await client.update(id: item.id, snapshot: snapshot)
            if uid != account() || !client.authorized {
                for id in markRetiring([item.id]) { await client.end(id: id) }
            }
        } else {
            for id in markRetiring([item.id]) { await client.end(id: id) }
        }
    }

    private func canRefresh(_ item: SkyActivityRecord, owner uid: String, epoch: UUID, input current: SkyLiveInput) -> Bool {
        epoch == generation && uid == account() && current == input() && client.authorized && client.foreground &&
            !Task.isCancelled && !retiring.contains(item.id) &&
            client.records().contains { $0.id == item.id && $0.ownerTag == Self.ownerTag(uid) && $0.endsAt > now() }
    }

    private func markRetiring(_ ids: [String]) -> [String] {
        let existing = Set(client.records().map(\.id))
        let added = ids.filter { existing.contains($0) && retiring.insert($0).inserted }
        entries.removeAll { retiring.contains($0.id) }
        return added
    }

    private func acquireRefresh(_ id: String) async {
        while refreshLocks.contains(id) {
            await withCheckedContinuation { refreshWaiters[id, default: []].append($0) }
        }
        refreshLocks.insert(id)
    }

    private func releaseRefresh(_ id: String) {
        refreshLocks.remove(id)
        let waiting = refreshWaiters.removeValue(forKey: id) ?? []
        for waiter in waiting { waiter.resume() }
    }
}
