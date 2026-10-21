import Foundation
import Observation

/// Where the reader's profile lives on this device (Android: UserManager.saveProfile/loadProfile).
///
/// The root view shows onboarding while this is empty and the main app once it holds a profile.
@Observable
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
    }

    /// Saves the profile here and, for a signed-in account, to the cloud backup too ([backup]
    /// false when the profile has just come from there).
    func save(_ profile: UserProfile, backup: Bool = true) {
        var normalized = profile
        normalized.name = normalizeDisplayName(profile.name)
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
}
