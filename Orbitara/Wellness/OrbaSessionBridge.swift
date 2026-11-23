import FirebaseAuth

@MainActor enum OrbaSessionBridge {
    static func make() -> OrbaSession {
        OrbaSession(session: ProfileStore.shared.lease, currentSession: { current })
    }

    private static var current: ProfileSessionLease? {
        let auth = AuthService.shared, profiles = ProfileStore.shared
        let sdk = Auth.auth().currentUser.map { ProfileIdentity(key: $0.uid, isGuest: $0.isAnonymous) } ?? .local
        guard auth.profileIdentity == sdk, profiles.profile != nil, profiles.recoveryPhase == .none,
              !auth.showsBlockedCredential, auth.deletingAccount == nil else { return nil }
        return profiles.lease
    }
}
