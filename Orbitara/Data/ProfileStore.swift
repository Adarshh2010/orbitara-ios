import Foundation
import Observation

/// Where the reader's profile lives on this device (Android: UserManager.saveProfile/loadProfile).
///
/// The root view shows onboarding while this is empty and the main app once it holds a profile.
@MainActor @Observable
final class ProfileStore {
    static let shared = ProfileStore()

    private(set) var profile: UserProfile?

    private static let profileKey = "orbitara.profile"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let preview = DebugLaunch.homeProfile {
            profile = preview
            return
        }
        profile = defaults.data(forKey: Self.profileKey)
            .flatMap { try? JSONDecoder().decode(UserProfile.self, from: $0) }
        if var profile, profile.avatarId.isEmpty {
            profile.avatarId = AvatarCatalogBridge.randomID(profile.gender)
            save(profile, backup: false)
        }
    }

    /// Saves the profile here and, for a signed-in account, to the cloud backup too ([backup]
    /// false when the profile has just come from there).
    func save(_ profile: UserProfile, backup: Bool = true) {
        var normalized = profile
        normalized.name = normalizeDisplayName(profile.name)
        if normalized.avatarId.isEmpty { normalized.avatarId = AvatarCatalogBridge.randomID(normalized.gender) }
        if let data = try? JSONEncoder().encode(normalized) {
            defaults.set(data, forKey: Self.profileKey)
        }
        self.profile = normalized
        if backup { Task { await CloudBackup.sync(normalized) } }
    }

    /// Signing out, or deleting the account: back to onboarding.
    func clear() {
        defaults.removeObject(forKey: Self.profileKey)
        profile = nil
    }

    /// Apply to the latest profile, so an older picker cannot undo an edited name/birth detail.
    @discardableResult
    func updateAvatar(_ id: String, expectedAccount: String) -> Bool {
        guard expectedAccount == AuthService.shared.accountKey, AvatarCatalogBridge.contains(id),
              var latest = profile else { return false }
        latest.avatarId = id
        // Android's avatar is device-local; its Firestore backup allowlist has no avatar field.
        save(latest, backup: false)
        return true
    }
}
