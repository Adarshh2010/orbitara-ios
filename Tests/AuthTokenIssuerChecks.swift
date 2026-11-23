import Foundation

@MainActor final class TokenHarness {
    let a = ProfileIdentity(key: "fixture-A", isGuest: false)
    var sdk: ProfileIdentity?
    var published: ProfileIdentity
    var epoch = UUID()
    var authenticating = false
    var values: [String?] = []
    var fetches: [Bool] = []
    var pauses = 0
    var onFetch: (() -> Void)?
    var onPause: (() -> Void)?
    init() { sdk = a; published = a }
    var proof: AuthSessionProof? {
        guard sdk == published, sdk != nil, !authenticating else { return nil }
        return .init(identity: published, lease: .init(owner: published.key, epoch: epoch))
    }
    func make() -> AuthTokenIssuer {
        AuthTokenIssuer(current: { self.proof }, fetch: { _, force in
            self.fetches.append(force)
            let action = self.onFetch; self.onFetch = nil; action?()
            await Task.yield()
            return self.values.isEmpty ? "fixture-token" : self.values.removeFirst()
        }, pause: {
            self.pauses += 1
            self.onPause?()
            await Task.yield()
        })
    }
}

@main enum AuthTokenIssuerChecks {
    static func expect(_ condition: Bool, _ message: String = "Token issuer check failed") { precondition(condition, message) }
    @MainActor static func main() async {
        let normal = TokenHarness(), issuer = normal.make()
        let proof = normal.proof!
        let receipt = await issuer.issue(proof)
        expect(receipt?.proof == proof && receipt?.token == "fixture-token" && normal.fetches == [false])
        normal.values = [nil, "refreshed"]
        expect(await issuer.issue(proof)?.token == "refreshed")
        expect(normal.fetches == [false, false, true] && normal.pauses == 1)

        let forced = TokenHarness(), forcedIssuer = forced.make()
        forced.values = [nil]
        expect(await forcedIssuer.issue(forced.proof!, force: true) == nil && forced.fetches == [true] && forced.pauses == 0)
        let sdkLag = TokenHarness(), lagIssuer = sdkLag.make(), old = sdkLag.proof!
        sdkLag.sdk = .init(key: "fixture-B", isGuest: false)
        expect(await lagIssuer.issue(old) == nil && sdkLag.fetches.isEmpty)
        let during = TokenHarness(), duringIssuer = during.make()
        during.onFetch = { during.sdk = .init(key: "fixture-B", isGuest: false) }
        expect(await duringIssuer.issue(during.proof!) == nil && during.fetches == [false])
        let roundTrip = TokenHarness(), roundIssuer = roundTrip.make()
        roundTrip.values = [nil]
        roundTrip.onPause = { roundTrip.epoch = UUID() }
        expect(await roundIssuer.issue(roundTrip.proof!) == nil && roundTrip.fetches == [false])
        let role = TokenHarness(), roleIssuer = role.make(), roleProof = role.proof!
        role.sdk = .init(key: role.a.key, isGuest: true)
        expect(await roleIssuer.issue(roleProof) == nil && role.fetches.isEmpty)
        let canceled = TokenHarness(), canceledIssuer = canceled.make()
        canceled.onFetch = { withUnsafeCurrentTask { $0?.cancel() } }
        let canceledTask = Task { await canceledIssuer.issue(canceled.proof!) }
        expect(await canceledTask.value == nil)
        let malformed = AuthSessionProof(identity: normal.a, lease: .init(owner: "fixture-B", epoch: UUID()))
        var malformedFetches = 0
        let malformedIssuer = AuthTokenIssuer(current: { malformed }, fetch: { _, _ in malformedFetches += 1; return "fixture-token" })
        expect(await malformedIssuer.issue(malformed) == nil && malformedFetches == 0)

        // Guest creation is shared; a credential mutation waits until its SDK operation finishes.
        let guest = ProfileIdentity(key: "fixture-guest", isGuest: true)
        var creates = 0, credentialStarted = false, credentialMayProceed = false
        var continuations: [CheckedContinuation<ProfileIdentity?, Never>] = []
        let create: @MainActor () async -> ProfileIdentity? = {
            creates += 1
            return await withCheckedContinuation { continuations.append($0) }
        }
        func waitFor(_ condition: @MainActor () -> Bool) async {
            let deadline = ContinuousClock.now.advanced(by: .seconds(3))
            while ContinuousClock.now < deadline { if condition() { return }; try? await Task.sleep(for: .milliseconds(1)) }
            preconditionFailure("Expected token fixture suspension not reached")
        }
        let one = Task { await issuer.createGuest(create) }
        await waitFor { creates == 1 }
        let two = Task { await issuer.createGuest(create) }
        let credentials = Task {
            credentialStarted = true
            await issuer.waitForGuestCreation()
            credentialMayProceed = true
        }
        await waitFor { credentialStarted }
        for _ in 0..<20 { await Task.yield() }
        expect(creates == 1 && !credentialMayProceed)
        one.cancel() // One canceled requester must not cancel a shared, already-issued SDK call.
        continuations.removeFirst().resume(returning: guest)
        let oneValue = await one.value, twoValue = await two.value
        await credentials.value
        expect(oneValue == guest && twoValue == guest && creates == 1 && credentialMayProceed)
        let next = await issuer.createGuest { creates += 1; return guest }
        expect(next == guest && creates == 2, "Only an in-flight creation is shared, not future sessions")
        var createdAfterCancel = false
        let canceledCreation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await issuer.createGuest { createdAfterCancel = true; return guest }
        }
        expect(await canceledCreation.value == nil && !createdAfterCancel)
        print("Auth token checks passed: proof coherence, normal/forced refresh, retry-delay epochs, SDK role changes, cancellation, coalesced guest creation and credential-wait ordering. Fake identities/tokens only; no Firebase or preferences.")
    }
}
