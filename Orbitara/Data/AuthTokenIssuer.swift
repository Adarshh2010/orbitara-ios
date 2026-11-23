import Foundation

nonisolated struct AuthSessionProof: Equatable, Sendable {
    let identity: ProfileIdentity
    let lease: ProfileSessionLease
}

/// Memory-only authorization; token text is never persisted or used as a log value.
nonisolated struct AuthTokenReceipt: Sendable {
    let proof: AuthSessionProof
    let token: String
}

nonisolated enum AppConfigurationAuthorization: Sendable {
    case publicRead
    case session(AuthTokenReceipt)
    case unavailable
}

/// Rechecks SDK/publication coherence around every suspension. Firebase stays in the adapter.
@MainActor final class AuthTokenIssuer {
    private let current: @MainActor () -> AuthSessionProof?
    private let fetch: @MainActor (AuthSessionProof, Bool) async -> String?
    private let pause: @MainActor () async -> Void
    private struct GuestFlight { let id: UUID; let work: Task<ProfileIdentity?, Never> }
    private var guestFlight: GuestFlight?

    init(current: @escaping @MainActor () -> AuthSessionProof?,
         fetch: @escaping @MainActor (AuthSessionProof, Bool) async -> String?,
         pause: @escaping @MainActor () async -> Void = { try? await Task.sleep(for: .milliseconds(700)) }) {
        self.current = current; self.fetch = fetch; self.pause = pause
    }

    func isCurrent(_ proof: AuthSessionProof) -> Bool {
        !Task.isCancelled && !proof.identity.key.isEmpty && proof.identity.key == proof.lease.owner && current() == proof
    }

    func issue(_ proof: AuthSessionProof, force: Bool = false) async -> AuthTokenReceipt? {
        guard isCurrent(proof) else { return nil }
        let token = await fetch(proof, force)
        guard isCurrent(proof) else { return nil }
        if let token, !token.isEmpty { return AuthTokenReceipt(proof: proof, token: token) }
        guard !force else { return nil }
        await pause()
        guard isCurrent(proof) else { return nil }
        let refreshed = await fetch(proof, true)
        guard isCurrent(proof), let refreshed, !refreshed.isEmpty else { return nil }
        return AuthTokenReceipt(proof: proof, token: refreshed)
    }

    func createGuest(_ create: @escaping @MainActor () async -> ProfileIdentity?) async -> ProfileIdentity? {
        guard !Task.isCancelled else { return nil }
        if let guestFlight { return await guestFlight.work.value }
        let id = UUID()
        let work = Task { @MainActor in await create() }
        guestFlight = GuestFlight(id: id, work: work)
        let value = await work.value
        if guestFlight?.id == id { guestFlight = nil }
        return value
    }

    /// Credential changes wait for an already-issued guest creation before mutating Firebase.
    func waitForGuestCreation() async { if let guestFlight { _ = await guestFlight.work.value } }
}
