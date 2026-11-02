import Foundation

/// Shared by the login sheet and root recovery UI; one read for a particular session.
@MainActor final class ProfileRecoveryCoordinator {
    private struct Flight { let id: UUID; let lease: ProfileSessionLease; let work: Task<ProfileRecoveryOutcome, Never> }
    private let profiles: ProfileStore
    private let fetch: @MainActor (ProfileSessionLease) async -> ProfileReadResult
    private let missing: @MainActor () -> Void
    private var flight: Flight?
    init(profiles: ProfileStore, fetch: @escaping @MainActor (ProfileSessionLease) async -> ProfileReadResult,
         missing: @escaping @MainActor () -> Void) {
        self.profiles = profiles; self.fetch = fetch; self.missing = missing
    }
    func recover(expected: ProfileSessionLease) async -> ProfileRecoveryOutcome {
        guard profiles.isCurrent(expected), !Task.isCancelled else { return .accountChanged }
        if let flight, profiles.isCurrent(flight.lease) {
            let result = await flight.work.value
            return profiles.isCurrent(expected) ? result : .accountChanged
        }
        flight?.work.cancel()
        guard let lease = profiles.beginRecovery() else {
            return profiles.recoveryPhase == .unconfirmed ? .unconfirmed : .accountChanged
        }
        let id = UUID()
        let work = Task { @MainActor in
            let response = await self.fetch(lease)
            guard self.profiles.isCurrent(lease) else { return ProfileRecoveryOutcome.accountChanged }
            guard !Task.isCancelled else { self.profiles.recoveryFailed(lease); return .failed }
            switch response {
            case .profile(let value):
                guard self.profiles.applyRecovered(value, lease: lease) else { return .accountChanged }
                return .restored
            case .missing:
                self.missing()
                return self.profiles.recoveryMissing(lease) ? .missing : .accountChanged
            case .failed:
                self.profiles.recoveryFailed(lease)
                return .failed
            case .accountChanged:
                self.profiles.recoveryFailed(lease)
                return .failed
            }
        }
        flight = Flight(id: id, lease: lease, work: work)
        let result = await work.value
        if flight?.id == id { flight = nil }
        return profiles.isCurrent(expected) ? result : .accountChanged
    }
}
