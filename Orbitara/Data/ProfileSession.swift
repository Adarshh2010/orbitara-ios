import Foundation

nonisolated struct ProfileIdentity: Equatable, Sendable {
    let key: String
    let isGuest: Bool
    static let local = ProfileIdentity(key: "local", isGuest: true)
}
nonisolated struct ProfileSessionLease: Hashable, Sendable {
    let owner: String
    let epoch: UUID
}
nonisolated enum ProfileAuthenticationKind: Equatable, Sendable { case login, signup }
nonisolated struct ProfileAuthenticationAttempt: Equatable, Sendable {
    let id: UUID
    let kind: ProfileAuthenticationKind
    let initialIdentity: ProfileIdentity
    let recordRevision: UUID
}
nonisolated enum ProfileRecoveryPhase: Equatable, Sendable {
    case none, waiting, loading, failed, unconfirmed, needsProfile, profileMissing, localUnavailable
}
@MainActor enum ProfileReadResult {
    case profile(UserProfile), missing, failed, accountChanged
}
nonisolated enum ProfileRecoveryOutcome: Equatable, Sendable {
    case restored, needsProfile, missing, failed, accountChanged, unconfirmed
}
