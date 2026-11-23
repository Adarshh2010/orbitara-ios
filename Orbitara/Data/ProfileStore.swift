import Foundation
import Observation

/// Where the reader's profile lives on this device (Android: UserManager.saveProfile/loadProfile).
///
/// The root view uses the profile and recovery phase to open the app, recovery, or onboarding.
@MainActor @Observable
final class ProfileStore {
    static let shared = ProfileStore()

    private struct Record: Codable { let schema: Int; let owner: String; let profile: UserProfile }
    private var storedProfile: UserProfile?
    private var storedOwner = ""
    private var recordRevision = UUID()
    private(set) var sessionEpoch = UUID()
    private(set) var onboardingScope = UUID()
    private var phaseOwner = ""
    private var phase: ProfileRecoveryPhase = .none
    private var authentication: ProfileAuthenticationAttempt?
    private var loadFailed = false
    private static let profileKey = "orbitara.profile"
    private static let pendingSignupPrefix = "orbitara.pendingNewProfile."
    private let defaults: UserDefaults
    private let identity: @MainActor () -> ProfileIdentity

    var profile: UserProfile? {
        guard storedOwner == identity().key, recoveryPhase != .unconfirmed else { return nil }
        return storedProfile
    }
    var authenticationKind: ProfileAuthenticationKind? { authentication?.kind }
    var recoveryPhase: ProfileRecoveryPhase { phaseOwner == identity().key ? phase : .none }
    var needsRecovery: Bool { [.waiting, .loading, .failed, .unconfirmed, .profileMissing, .localUnavailable].contains(recoveryPhase) }
    var canEnterOnboarding: Bool {
        if authenticationKind == .signup { return true }
        return identity().isGuest ? !needsRecovery : recoveryPhase == .needsProfile
    }
    var lease: ProfileSessionLease { .init(owner: identity().key, epoch: sessionEpoch) }
    func isCurrent(_ lease: ProfileSessionLease) -> Bool { lease.owner == identity().key && lease.epoch == sessionEpoch }

    init(defaults: UserDefaults = .standard,
         identity: @escaping @MainActor () -> ProfileIdentity = { AuthService.shared.profileIdentity }) {
        self.defaults = defaults; self.identity = identity
        loadRecord()
    }
    private func loadRecord() {
        let current = identity()
        storedProfile = nil; storedOwner = ""; loadFailed = false
        if let preview = DebugLaunch.homeProfile { storedProfile = preview; storedOwner = current.key }
        else if let bytes = defaults.data(forKey: Self.profileKey) {
            if let record = try? JSONDecoder().decode(Record.self, from: bytes), record.schema == 1,
               !record.owner.isEmpty, record.profile.hasValidBirthDate {
                storedProfile = record.profile; storedOwner = record.owner
            } else if let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                      object["schema"] == nil, object["name"] is String, object["birthDay"] is Int,
                      let legacy = try? JSONDecoder().decode(UserProfile.self, from: bytes), legacy.hasValidBirthDate {
                // The old single installation profile is claimed once by its current session.
                storedProfile = legacy; storedOwner = current.key
                _ = writeRecord(legacy, owner: current.key)
            } else { loadFailed = true }
        }
        phaseOwner = current.key
        phase = loadFailed && current.isGuest ? .localUnavailable : (!current.isGuest && storedOwner != current.key ? .waiting : .none)
        if var value = profile, value.avatarId.isEmpty {
            value.avatarId = AvatarCatalogBridge.randomID(value.gender)
            _ = writeRecord(value, owner: current.key)
        }
    }

    @discardableResult
    func save(_ profile: UserProfile, backup: Bool = true, expectedAccount: String? = nil, expectedLease: ProfileSessionLease? = nil) -> Bool {
        let current = identity()
        guard expectedAccount == nil || expectedAccount == current.key,
              expectedLease.map({ isCurrent($0) }) ?? true,
              !loadFailed, [.none, .needsProfile].contains(recoveryPhase) else { return false }
        guard writeRecord(profile, owner: current.key) else { return false }
        clearPendingSignup(owner: current.key)
        phaseOwner = current.key; phase = .none
        if backup, let committed = storedProfile {
            let ticket = lease
            Task {
                guard self.isCurrent(ticket), self.profile == committed else { return }
                await CloudBackup.sync(committed, expectedAccount: ticket.owner)
            }
        }
        return true
    }
    private func writeRecord(_ value: UserProfile, owner: String) -> Bool {
        guard !owner.isEmpty, value.hasValidBirthDate else { return false }
        var normalized = value
        normalized.name = normalizeDisplayName(value.name)
        if normalized.avatarId.isEmpty { normalized.avatarId = AvatarCatalogBridge.randomID(normalized.gender) }
        guard let data = try? JSONEncoder().encode(Record(schema: 1, owner: owner, profile: normalized)) else { return false }
        defaults.set(data, forKey: Self.profileKey)
        storedProfile = normalized; storedOwner = owner; recordRevision = UUID(); loadFailed = false
        return true
    }

    /// Called synchronously with Auth publication. Guest-to-guest changes preserve the local reader.
    func identityChanged(from previous: ProfileIdentity, to next: ProfileIdentity) {
        guard previous != next else { return }
        sessionEpoch = UUID()
        let guestSignup = authentication?.kind == .signup && authentication?.initialIdentity.isGuest == true
        if !(previous.isGuest && next.isGuest) && !guestSignup { onboardingScope = UUID() }
        if previous.isGuest, next.isGuest, storedOwner == previous.key, let value = storedProfile {
            _ = writeRecord(value, owner: next.key)
        }
        phaseOwner = next.key
        if next.isGuest { phase = loadFailed ? .localUnavailable : .none }
        else if authentication?.kind == .signup { phase = .unconfirmed }
        else { phase = storedOwner == next.key && storedProfile != nil ? .none : .waiting }
    }
    func beginAuthentication(_ kind: ProfileAuthenticationKind) -> ProfileAuthenticationAttempt? {
        guard authentication == nil else { return nil }
        let attempt = ProfileAuthenticationAttempt(id: UUID(), kind: kind, initialIdentity: identity(), recordRevision: recordRevision)
        authentication = attempt
        return attempt
    }
    func isAuthenticationCurrent(_ attempt: ProfileAuthenticationAttempt) -> Bool { authentication == attempt }
    @discardableResult
    func finishAuthentication(_ attempt: ProfileAuthenticationAttempt, succeeded: Bool, createdAccount: Bool = false) -> Bool {
        guard authentication == attempt else { return false }
        authentication = nil
        guard succeeded, !identity().isGuest else { return false }
        let current = identity()
        phaseOwner = current.key
        if attempt.kind == .signup {
            guard createdAccount else { phase = .unconfirmed; return false }
            if attempt.initialIdentity.isGuest, storedOwner == attempt.initialIdentity.key,
               recordRevision == attempt.recordRevision, let value = storedProfile {
                _ = writeRecord(value, owner: current.key)
            }
            if storedOwner == current.key && storedProfile != nil {
                clearPendingSignup(owner: current.key)
                phase = .none
            } else {
                defaults.set(true, forKey: Self.pendingSignupPrefix + current.key)
                phase = .needsProfile
            }
        } else if storedOwner == current.key && storedProfile != nil {
            clearPendingSignup(owner: current.key)
            phase = .none
        } else {
            phase = .waiting
        }
        return true
    }
    func allowCurrentAccountRecovery() {
        guard !identity().isGuest else { return }
        onboardingScope = UUID()
        phaseOwner = identity().key; phase = .waiting
    }
    func beginRecovery() -> ProfileSessionLease? {
        guard !identity().isGuest, authentication == nil, [.waiting, .loading, .failed, .profileMissing].contains(recoveryPhase) else { return nil }
        phaseOwner = identity().key; phase = .loading
        return lease
    }
    @discardableResult func applyRecovered(_ value: UserProfile, lease: ProfileSessionLease) -> Bool {
        guard isCurrent(lease), recoveryPhase == .loading, writeRecord(value, owner: lease.owner) else { return false }
        clearPendingSignup(owner: lease.owner)
        phase = .none
        return true
    }
    func recoveryMissing(_ lease: ProfileSessionLease) -> ProfileRecoveryOutcome {
        guard isCurrent(lease), recoveryPhase == .loading else { return .accountChanged }
        if storedOwner == lease.owner, let storedProfile {
            clearPendingSignup(owner: lease.owner)
            phase = .none
            // The same account still owns this device copy. Both cloud sources were empty,
            // so it is safe to back up the known profile rather than ask for a new one.
            Task {
                guard self.isCurrent(lease), self.profile == storedProfile else { return }
                await CloudBackup.sync(storedProfile, expectedAccount: lease.owner)
            }
            return .restored
        }
        if defaults.bool(forKey: Self.pendingSignupPrefix + lease.owner) {
            phase = .needsProfile
            return .needsProfile
        }
        phase = .profileMissing
        return .missing
    }

    func clearPendingSignup(owner: String) {
        defaults.removeObject(forKey: Self.pendingSignupPrefix + owner)
    }
    func recoveryFailed(_ lease: ProfileSessionLease) {
        guard isCurrent(lease) else { return }
        phaseOwner = lease.owner; phase = .failed
    }
    func retryLocalRecord() { sessionEpoch = UUID(); loadRecord() }

    enum EditError: LocalizedError, Equatable {
        case accountChanged, profileChanged, lockedDetails, invalidDetails, restorePending
        var errorDescription: String? {
            switch self {
            case .accountChanged: "Your account changed. Reopen Edit profile to continue."
            case .profileChanged: "Your profile changed while you were editing. Reopen Edit profile to review the latest details."
            case .lockedDetails: "Existing birth details can’t be changed here."
            case .invalidDetails: "Check your name and any new birth details."
            case .restorePending: "Your chart is still loading. Try this change after it has loaded."
            }
        }
    }

    /// Merge the editor's allowed changes, preserving newer portraits, preferences and details.
    func saveEdits(_ draft: UserProfile, original: UserProfile, expectedAccount: String) throws {
        guard expectedAccount == identity().key else { throw EditError.accountChanged }
        guard var latest = profile,
              latest.birthDay == original.birthDay, latest.birthMonth == original.birthMonth,
              latest.birthYear == original.birthYear else { throw EditError.profileChanged }
        guard draft.birthDay == original.birthDay, draft.birthMonth == original.birthMonth,
              draft.birthYear == original.birthYear else { throw EditError.lockedDetails }
        let name = normalizeDisplayName(draft.name)
        guard !name.isEmpty, name.count <= 40 else { throw EditError.invalidDetails }
        if name != normalizeDisplayName(original.name) {
            guard normalizeDisplayName(latest.name) == normalizeDisplayName(original.name) ||
                    normalizeDisplayName(latest.name) == name else { throw EditError.profileChanged }
            latest.name = name
        }
        if draft.birthTime != original.birthTime {
            guard original.mayAddBirthTime else { throw EditError.lockedDetails }
            if !draft.mayAddBirthTime {
                guard draft.birthTime.range(of: #"^([01][0-9]|2[0-3]):[0-5][0-9]$"#, options: .regularExpression) != nil else {
                    throw EditError.invalidDetails
                }
                guard latest.birthTime == original.birthTime || latest.birthTime == draft.birthTime else { throw EditError.profileChanged }
                latest.birthTime = draft.birthTime
            }
        }
        let originalPlace = Place(original), draftPlace = Place(draft)
        if draftPlace != originalPlace {
            guard original.mayAddBirthPlace else { throw EditError.lockedDetails }
            guard !draft.mayAddBirthPlace else { throw EditError.invalidDetails }
            guard Place(latest) == originalPlace || Place(latest) == draftPlace else { throw EditError.profileChanged }
            latest.birthPlace = draft.birthPlace.trimmingCharacters(in: .whitespacesAndNewlines)
            latest.latitude = draft.latitude; latest.longitude = draft.longitude; latest.timeZoneId = draft.timeZoneId
        }
        if latest != profile, !save(latest, expectedAccount: expectedAccount) { throw EditError.restorePending }
    }

    private struct Place: Equatable {
        let name: String; let latitude: Double?; let longitude: Double?; let zone: String?
        init(_ profile: UserProfile) {
            name = profile.birthPlace.trimmingCharacters(in: .whitespacesAndNewlines)
            latitude = profile.latitude.flatMap { $0.isFinite ? $0 : nil }
            longitude = profile.longitude.flatMap { $0.isFinite ? $0 : nil }
            zone = profile.timeZoneId
        }
    }

    /// Signing out, or deleting the account: back to onboarding.
    func clear() {
        defaults.removeObject(forKey: Self.profileKey)
        storedProfile = nil; storedOwner = ""; recordRevision = UUID(); sessionEpoch = UUID(); onboardingScope = UUID(); loadFailed = false
        authentication = nil
        phaseOwner = identity().key; phase = identity().isGuest ? .none : .waiting
    }

    /// Apply to the latest profile, so an older picker cannot undo an edited name/birth detail.
    @discardableResult
    func updateAvatar(_ id: String, expectedAccount: String) -> Bool {
        guard expectedAccount == identity().key, AvatarCatalogBridge.contains(id),
              var latest = profile else { return false }
        latest.avatarId = id
        // Android's avatar is device-local; its Firestore backup allowlist has no avatar field.
        return save(latest, backup: false, expectedAccount: expectedAccount)
    }
}
