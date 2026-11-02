import FirebaseAuth
import Foundation
import Observation
import UIKit

/// Foreground/save/manual reconciliation. Pending operations survive app closure; there is no
/// recurring timer or background-job promise. A retry never changes the result of a local save.
@MainActor @Observable final class JournalCloudBridge {
    enum Phase: Equatable { case idle, syncing, waiting, current, paused }
    static let shared = JournalCloudBridge()
    @ObservationIgnored private lazy var coordinator = JournalSyncCoordinator(store: .shared, client: FirestoreJournalClient(), account: Self.account)
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var ticket = UUID()
    @ObservationIgnored private var runningOwner: String?
    @ObservationIgnored private var queuedOwner: String?
    @ObservationIgnored private var suspensions: [String: Set<UUID>] = [:]
    private var phaseOwner = ""
    private var phase: Phase = .idle

    private static func account() -> String? {
        guard let user = Auth.auth().currentUser, !user.isAnonymous,
              AuthService.shared.isSignedIn, AuthService.shared.accountKey == user.uid else { return nil }
        return user.uid
    }
    func phase(owner: String) -> Phase {
        if suspensions[owner]?.isEmpty == false { return .paused }
        return phaseOwner == owner ? phase : .idle
    }
    func request(owner: String) {
        guard Self.account() == owner, UIApplication.shared.applicationState == .active,
              suspensions[owner]?.isEmpty != false else { return }
        if worker != nil { queuedOwner = owner; return }
        let epoch = UUID(); ticket = epoch; runningOwner = owner
        phaseOwner = owner; phase = .syncing
        worker = Task {
            let result = await coordinator.synchronize(owner: owner)
            if ticket == epoch, Self.account() == owner {
                phase = result == .success ? .current : result == .retry ? .waiting : .idle
            }
            worker = nil; runningOwner = nil
            let next = queuedOwner; queuedOwner = nil
            if let next { request(owner: next) }
        }
    }
    func refresh() async {
        guard let owner = Self.account() else { return }
        request(owner: owner)
        while let worker, Self.account() == owner, !Task.isCancelled { await worker.value }
    }
    func cancel() {
        ticket = UUID(); queuedOwner = nil
        coordinator.cancel(); worker?.cancel()
        phaseOwner = ""; phase = .idle
    }
    func suspend(owner: String) -> UUID {
        let token = UUID(); suspensions[owner, default: []].insert(token)
        if runningOwner == owner { cancel() }
        return token
    }
    func resume(owner: String, token: UUID) {
        suspensions[owner]?.remove(token)
        if suspensions[owner]?.isEmpty == true { suspensions.removeValue(forKey: owner); request(owner: owner) }
    }
    func completedErasure(owner: String) { suspensions.removeValue(forKey: owner) }
}
