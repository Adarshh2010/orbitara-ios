import Foundation

extension ProfileRecoveryCoordinator {
    static let shared = ProfileRecoveryCoordinator(profiles: .shared, fetch: { lease in
        await CloudBackup.restore(expectedAccount: lease.owner, stillCurrent: { ProfileStore.shared.isCurrent(lease) })
    }, missing: {})
}
