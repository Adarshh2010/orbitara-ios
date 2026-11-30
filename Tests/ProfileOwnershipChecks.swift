import Foundation

@MainActor enum DebugLaunch { static var homeProfile: UserProfile? }
@MainActor enum AvatarCatalogBridge {
    static func randomID(_ value: String) -> String { "fixture" }
    static func contains(_ value: String) -> Bool { value == "fixture" }
}
@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "fixture-A"
    var profileIdentity: ProfileIdentity { .init(key: accountKey, isGuest: true) }
}
@MainActor enum CloudBackup {
    static var requests: [String] = []
    static func sync(_ value: UserProfile, expectedAccount: String) async { requests.append(expectedAccount) }
}

@MainActor private final class IdentityBox { var value: ProfileIdentity; init(_ value: ProfileIdentity) { self.value = value } }

@MainActor private final class Reads {
    var leases: [ProfileSessionLease] = []
    var continuations: [CheckedContinuation<ProfileReadResult, Never>] = []
    var missing = 0
    func fetch(_ lease: ProfileSessionLease) async -> ProfileReadResult {
        leases.append(lease)
        return await withCheckedContinuation { continuations.append($0) }
    }
    func wait(_ count: Int) async {
        for _ in 0..<1000 { if continuations.count == count { return }; await Task.yield() }
        preconditionFailure("Recovery did not reach its fake transport")
    }
}

@main enum ProfileOwnershipChecks {
    @MainActor static func main() async throws {
        let suite = "orbitara.profile-ownership.fixture.\(UUID())", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = ProfileIdentity(key: "fixture-A", isGuest: false), b = ProfileIdentity(key: "fixture-B", isGuest: false)
        var identity = a
        var first = UserProfile(); first.name = "Fixture A"; first.birthYear = "1998"; first.birthMonth = 6; first.birthDay = 18
        var second = first; second.name = "Fixture B"; second.birthMonth = 12
        defaults.set(try JSONEncoder().encode(first), forKey: "orbitara.profile")
        let store = ProfileStore(defaults: defaults, identity: { identity })
        precondition(store.profile?.name == first.name)
        let migrated = try JSONSerialization.jsonObject(with: defaults.data(forKey: "orbitara.profile")!) as! [String: Any]
        precondition(migrated["schema"] as? Int == 1 && migrated["owner"] as? String == a.key)
        precondition(ProfileStore(defaults: defaults, identity: { a }).profile == store.profile)
        identity = b
        precondition(store.profile == nil, "A's profile must hide before any asynchronous reset")
        identity = a
        func transition(_ next: ProfileIdentity) {
            store.identityChanged(from: identity, to: next); identity = next
        }
        let oldLease = store.lease, oldScope = store.onboardingScope
        transition(b)
        precondition(store.onboardingScope != oldScope)
        precondition(store.recoveryPhase == .waiting && !store.save(first, backup: false, expectedAccount: a.key))
        let restarted = ProfileStore(defaults: defaults, identity: { identity })
        precondition(restarted.profile == nil && restarted.recoveryPhase == .waiting)
        transition(a)
        precondition(!store.isCurrent(oldLease), "A to B to A must invalidate A's old session proof")
        precondition(!store.save(second, backup: false, expectedLease: oldLease))
        transition(b)

        let reads = Reads()
        let coordinator = ProfileRecoveryCoordinator(profiles: store, fetch: reads.fetch, missing: { reads.missing += 1 })
        let leaseB = store.lease
        let one = Task { await coordinator.recover(expected: leaseB) }
        await reads.wait(1)
        let two = Task { await coordinator.recover(expected: leaseB) }
        for _ in 0..<20 { await Task.yield() }
        precondition(reads.leases.count == 1 && store.profile == nil)
        reads.continuations.removeFirst().resume(returning: .profile(second))
        let oneResult = await one.value, twoResult = await two.value
        precondition(oneResult == .restored && twoResult == .restored && store.profile?.name == second.name)
        let restoredAgain = await coordinator.recover(expected: leaseB)
        precondition(restoredAgain == .restored, "A later login callback must see the same completed restore")
        let reopened = ProfileStore(defaults: defaults, identity: { b })
        precondition(reopened.profile?.name == second.name)
        let loginWithSavedChart = reopened.beginAuthentication(.login)!
        precondition(reopened.finishAuthentication(loginWithSavedChart, succeeded: true))
        let cachedRecovery = ProfileRecoveryCoordinator(
            profiles: reopened,
            fetch: { _ in preconditionFailure("An owned chart should open without waiting for the cloud") },
            missing: {}
        )
        let cachedResult = await cachedRecovery.recover(expected: reopened.lease)
        precondition(cachedResult == .restored && reopened.profile?.name == second.name)
        transition(a)
        let lateA = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1)
        let staleContinuation = reads.continuations.removeFirst()
        transition(b); store.allowCurrentAccountRecovery()
        let nextB = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1)
        reads.continuations.removeFirst().resume(returning: .profile(second))
        let currentResult = await nextB.value
        staleContinuation.resume(returning: .profile(first))
        let lateResult = await lateA.value
        precondition(currentResult == .restored && lateResult == .accountChanged && store.profile?.name == second.name)
        store.allowCurrentAccountRecovery()
        let failure = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1); reads.continuations.removeFirst().resume(returning: .failed)
        let failureResult = await failure.value
        precondition(failureResult == .failed && store.recoveryPhase == .failed)
        precondition(!store.save(first, backup: false))
        let retry = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1); reads.continuations.removeFirst().resume(returning: .missing)
        let retryResult = await retry.value
        precondition(retryResult == .restored && store.profile?.name == second.name && store.recoveryPhase == .none && reads.missing == 0,
                     "A server miss must not wipe the signed-in account’s existing device copy")

        transition(a)
        let existingLogin = store.beginAuthentication(.login)!
        precondition(store.finishAuthentication(existingLogin, succeeded: true))
        let missing = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1); reads.continuations.removeFirst().resume(returning: .missing)
        let missingResult = await missing.value
        precondition(missingResult == .missing && store.profile == nil && store.recoveryPhase == .profileMissing && reads.missing == 1)
        precondition(!store.canEnterOnboarding && !store.save(first, backup: false, expectedLease: store.lease),
                     "Signing in to an existing account must not authorize onboarding or a replacement profile")
        let reopenedWithoutChart = ProfileStore(defaults: defaults, identity: { a })
        precondition(reopenedWithoutChart.recoveryPhase == .waiting && !reopenedWithoutChart.canEnterOnboarding,
                     "Reopening the app after a missing profile must go back to recovery")
        precondition(ProfileStore(defaults: defaults, identity: { b }).profile?.name == second.name)

        let savedMirror = ["name": "Saved profile", "birthDate": "1996-02-29", "birthPlace": "Mumbai", "birthTime": "06:40"]
        let incomplete = ["profile_name": "Backup name", "profile_birthDay": "29"]
        let fromMirror = CloudProfileDecoder.restore(backup: incomplete, mirror: savedMirror, fallbackName: "Provider name")
        guard case .profile(let restored) = fromMirror else { preconditionFailure("An incomplete backup hid the existing profile") }
        precondition(restored.name == "Saved profile" && restored.birthDay == 29 && restored.birthTime == "06:40")
        let backToProfile = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1); reads.continuations.removeFirst().resume(returning: fromMirror)
        let backResult = await backToProfile.value
        precondition(backResult == .restored && store.profile?.name == "Saved profile")

        let legacyBackup: [String: Any] = [
            "profile_name": "  Backup name  ", "profile_birthYear": 2000, "profile_birthMonth": "02",
            "profile_birthDay": 29, "profile_birthTime": "unknown", "profile_birthPlace": "Pune",
        ]
        guard case .profile(let fromBackup) = CloudProfileDecoder.restore(backup: legacyBackup, mirror: savedMirror, fallbackName: "Provider name")
        else { preconditionFailure("Stored Android/legacy date values could not be opened") }
        precondition(fromBackup.name == "Backup name" && fromBackup.birthYear == "2000" && fromBackup.birthTime == "unknown")
        guard case .failed = CloudProfileDecoder.restore(backup: ["profile_birthDate": "1997-02-29"], mirror: [:], fallbackName: "Provider name")
        else { preconditionFailure("Malformed birth data is not the same as a missing profile") }
        guard case .missing = CloudProfileDecoder.restore(backup: ["streak": 9], mirror: ["name": "Provider name"], fallbackName: "Provider name")
        else { preconditionFailure("An identity mirror alone is not a completed profile") }
        guard case .profile(let unnamed) = CloudProfileDecoder.restore(backup: ["profile_name": NSNull()], mirror: ["birthDate": "1996-02-29"], fallbackName: nil)
        else { preconditionFailure("Recoverable birth details must open even if the saved display name is absent") }
        precondition(unnamed.name == "Reader" && unnamed.birthYear == "1996")

        store.allowCurrentAccountRecovery()
        let changedRead = Task { await coordinator.recover(expected: store.lease) }
        await reads.wait(1); reads.continuations.removeFirst().resume(returning: .accountChanged)
        let changedResult = await changedRead.value
        precondition(changedResult == .failed && store.recoveryPhase == .failed, "An interrupted read must not leave a permanent spinner")

        // Only a confirmed new account may receive an existing guest's profile.
        defaults.removePersistentDomain(forName: suite)
        let guestState = IdentityBox(.local)
        let signup = ProfileStore(defaults: defaults, identity: { guestState.value })
        precondition(signup.save(first, backup: false))
        let loginFromSignup = signup.beginAuthentication(.login)!
        signup.identityChanged(from: guestState.value, to: b); guestState.value = b
        precondition(signup.finishAuthentication(loginFromSignup, succeeded: true))
        precondition(signup.profile == nil && !signup.canEnterOnboarding)
        let returningReader = ProfileRecoveryCoordinator(profiles: signup, fetch: { _ in fromMirror }, missing: {})
        let returningResult = await returningReader.recover(expected: signup.lease)
        precondition(returningResult == .restored && signup.profile?.name == "Saved profile" && signup.profile?.birthTime == "06:40",
                     "Using an existing login from signup must open that account's chart instead of the new details")
        signup.identityChanged(from: guestState.value, to: .local); guestState.value = .local
        precondition(signup.save(first, backup: false))
        let anon = ProfileIdentity(key: "fixture-anonymous", isGuest: true)
        signup.identityChanged(from: guestState.value, to: anon); guestState.value = anon
        precondition(signup.profile?.name == first.name)
        let guestScope = signup.onboardingScope
        let attempt = signup.beginAuthentication(.signup)!
        precondition(signup.beginAuthentication(.login) == nil)
        signup.identityChanged(from: guestState.value, to: b); guestState.value = b
        precondition(signup.profile == nil && signup.recoveryPhase == .unconfirmed && signup.onboardingScope == guestScope)
        precondition(!signup.finishAuthentication(attempt, succeeded: true, createdAccount: false))
        precondition(signup.profile == nil && signup.beginRecovery() == nil)
        signup.clear(); guestState.value = anon
        signup.identityChanged(from: b, to: anon)
        precondition(signup.save(first, backup: false))
        let confirmed = signup.beginAuthentication(.signup)!
        signup.identityChanged(from: guestState.value, to: a); guestState.value = a
        precondition(signup.finishAuthentication(confirmed, succeeded: true, createdAccount: true))
        precondition(signup.profile?.name == first.name && signup.recoveryPhase == .none)
        let privateAttempt = signup.beginAuthentication(.signup)!
        signup.identityChanged(from: guestState.value, to: b); guestState.value = b
        precondition(signup.finishAuthentication(privateAttempt, succeeded: true, createdAccount: true))
        precondition(signup.profile == nil && signup.recoveryPhase == .needsProfile, "An existing private profile cannot be donated to another account")
        let unfinished = ProfileStore(defaults: defaults, identity: { b })
        let unfinishedRecovery = ProfileRecoveryCoordinator(profiles: unfinished, fetch: { _ in .missing }, missing: {})
        let unfinishedResult = await unfinishedRecovery.recover(expected: unfinished.lease)
        precondition(unfinishedResult == .needsProfile && unfinished.canEnterOnboarding,
                     "Only a verified new signup can resume profile setup after reopening")
        precondition(unfinished.save(second, backup: false))
        precondition(!defaults.bool(forKey: "orbitara.pendingNewProfile." + b.key))

        let privateScope = signup.onboardingScope
        signup.identityChanged(from: guestState.value, to: anon); guestState.value = anon
        precondition(signup.onboardingScope != privateScope, "Signing out must discard the private onboarding journey")
        precondition(signup.save(first, backup: false))
        let linkedAttempt = signup.beginAuthentication(.signup)!
        let linked = ProfileIdentity(key: anon.key, isGuest: false)
        let linkedScope = signup.onboardingScope
        signup.identityChanged(from: guestState.value, to: linked); guestState.value = linked
        precondition(signup.profile == nil && signup.onboardingScope == linkedScope)
        precondition(signup.finishAuthentication(linkedAttempt, succeeded: true, createdAccount: true))
        precondition(signup.profile?.name == first.name)
        let canceledAttempt = signup.beginAuthentication(.signup)!
        precondition(signup.isAuthenticationCurrent(canceledAttempt))
        let canceledLease = signup.lease
        signup.clear()
        precondition(signup.authenticationKind == nil && !signup.isCurrent(canceledLease))
        precondition(!signup.isAuthenticationCurrent(canceledAttempt))
        precondition(!signup.finishAuthentication(canceledAttempt, succeeded: true, createdAccount: true))

        // Draft ownership is separate from successful account creation and survives a restart.
        let savedOffer = try JSONDecoder().decode(OnboardingStep.self, from: Data("7".utf8))
        precondition(savedOffer == .offer)
        precondition(OnboardingStep.starting(saved: .offer, needsProfile: true) == .skyAssembly)
        precondition(OnboardingStep.starting(saved: .signup, needsProfile: true, signedIn: true) == .finish)
        precondition(OnboardingStep.starting(saved: .offer, needsProfile: true, signedIn: true) == .finish)
        precondition(OnboardingStep.starting(saved: .finish, needsProfile: true, signedIn: true) == .finish)
        precondition(OnboardingStep.starting(saved: .finish, needsProfile: true) == .skyAssembly)
        precondition(OnboardingStep.starting(saved: .lifeRating, needsProfile: true, signedIn: true) == .lifeRating)
        precondition(OnboardingStep.starting(saved: .notifications, needsProfile: true, signedIn: true) == .notifications)
        precondition(OnboardingStep.starting(saved: nil, needsProfile: true) == .birthday)
        precondition(OnboardingStep.starting(saved: nil, needsProfile: false) == .welcome)
        precondition(OnboardingStep.skyAssembly.next(signedIn: false) == .signup)
        precondition(OnboardingStep.skyAssembly.next(signedIn: true) == .finish)
        precondition(OnboardingStep.signup.next(signedIn: false) == nil)
        precondition(OnboardingStep.signup.next(signedIn: true) == .finish)
        precondition(OnboardingStep.offer.next(signedIn: true) == .finish)
        precondition(OnboardingStep.offer.next(signedIn: false) == nil)
        precondition(OnboardingStep.finish.next(signedIn: true) == nil)
        precondition(OnboardingVisit(step: .offer) != OnboardingVisit(step: .offer))
        let draft = OnboardingDraft(step: .signup, profile: first, aboutStage: 0, owner: anon.key)
        draft.save(defaults: defaults)
        precondition(OnboardingDraft.load(identity: anon, defaults: defaults)?.profile.name == first.name)
        precondition(OnboardingDraft.load(identity: b, defaults: defaults) == nil)
        OnboardingDraft.claimForSignup(owner: a.key, source: anon, defaults: defaults)
        precondition(OnboardingDraft.load(identity: a, defaults: defaults)?.profile.name == first.name)
        OnboardingDraft.claimForSignup(owner: b.key, source: a, defaults: defaults)
        precondition(OnboardingDraft.load(identity: b, defaults: defaults) == nil)
        let legacyDraft = OnboardingDraft(step: .birthday, profile: first, aboutStage: 1)
        legacyDraft.save(defaults: defaults)
        precondition(OnboardingDraft.load(identity: .local, defaults: defaults) != nil)
        precondition(OnboardingDraft.load(identity: a, defaults: defaults) == nil)

        // Malformed/future data stays intact until an explicit recovery/reset.
        defaults.set(Data("corrupt".utf8), forKey: "orbitara.profile")
        let protected = ProfileStore(defaults: defaults, identity: { ProfileIdentity.local })
        precondition(protected.recoveryPhase == .localUnavailable && !protected.save(first, backup: false))
        precondition(defaults.data(forKey: "orbitara.profile") == Data("corrupt".utf8))
        protected.clear(); precondition(protected.save(first, backup: false))
        let futureBytes = try JSONSerialization.data(withJSONObject: ["schema": 2, "owner": a.key, "profile": migrated["profile"]!])
        defaults.set(futureBytes, forKey: "orbitara.profile")
        let future = ProfileStore(defaults: defaults, identity: { ProfileIdentity.local })
        precondition(future.profile == nil && future.recoveryPhase == .localUnavailable)
        precondition(!future.save(first, backup: false) && defaults.data(forKey: "orbitara.profile") == futureBytes)

        var invalid = first
        invalid.birthMonth = 2
        invalid.birthDay = 31
        let invalidFields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(invalid))
        let invalidBytes = try JSONSerialization.data(withJSONObject: ["schema": 1, "owner": a.key, "profile": invalidFields])
        defaults.set(invalidBytes, forKey: "orbitara.profile")
        let invalidStore = ProfileStore(defaults: defaults, identity: { a })
        precondition(invalidStore.profile == nil && invalidStore.recoveryPhase == .waiting && !invalidStore.canEnterOnboarding)
        precondition(defaults.data(forKey: "orbitara.profile") == invalidBytes)
        let invalidRecovery = ProfileRecoveryCoordinator(profiles: invalidStore, fetch: { _ in .profile(first) }, missing: {})
        let invalidResult = await invalidRecovery.recover(expected: invalidStore.lease)
        precondition(invalidResult == .restored && invalidStore.profile?.birthDay == first.birthDay)
        precondition(!invalidStore.save(invalid, backup: false), "A profile with an impossible date cannot replace a recovered chart")
        print("Profile ownership checks passed: legacy owner migration, immediate A/B isolation, A/B/A epochs, durable restart, coalesced and late recovery, failure/retry/missing, verified guest signup, private-profile non-transfer, owner-bound drafts and corrupt-data preservation. Fake identities/transport and temporary preferences only.")
    }
}
