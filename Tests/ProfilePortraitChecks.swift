import Foundation

@MainActor enum DebugLaunch { static var homeProfile: UserProfile? }
@MainActor enum AvatarCatalogBridge {
    static var selections = 0
    static let female = "avatar_female_1"
    static let male = "avatar_male_1"
    static func randomID(_ gender: String) -> String {
        selections += 1
        return gender.lowercased() == "female" ? female : male
    }
    static func contains(_ id: String) -> Bool { [female, male].contains(id) }
}
@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader-A"
    var profileIdentity: ProfileIdentity { .init(key: accountKey, isGuest: true) }
}
@MainActor enum CloudBackup {
    static var syncs = 0
    static func sync(_ profile: UserProfile, expectedAccount: String) async { syncs += 1 }
}

@main enum ProfilePortraitChecks {
    @MainActor static func main() async throws {
        let suite = "orbitara.portrait.check.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var profile = UserProfile()
        profile.name = "  Priya   Shah "
        profile.gender = "Female"
        profile.birthDay = 18; profile.birthMonth = 6; profile.birthYear = "1998"
        defaults.set(try JSONEncoder().encode(profile), forKey: "orbitara.profile")

        let store = ProfileStore(defaults: defaults)
        precondition(store.profile?.avatarId == AvatarCatalogBridge.female && AvatarCatalogBridge.selections == 1)
        let reopened = ProfileStore(defaults: defaults)
        precondition(reopened.profile?.avatarId == AvatarCatalogBridge.female && AvatarCatalogBridge.selections == 1,
                     "An existing profile gets one stable portrait, rather than a new one on every open")
        var edited = store.profile!
        edited.name = "Priya Patel"; edited.birthTime = "08:45"
        store.save(edited, backup: false)
        precondition(store.updateAvatar(AvatarCatalogBridge.male, expectedAccount: "reader-A"))
        precondition(store.profile?.name == "Priya Patel" && store.profile?.birthTime == "08:45")
        precondition(ProfileStore(defaults: defaults).profile?.avatarId == AvatarCatalogBridge.male)
        precondition(!store.updateAvatar("../../portrait", expectedAccount: "reader-A"))
        precondition(store.profile?.avatarId == AvatarCatalogBridge.male)

        AuthService.shared.accountKey = "reader-B"
        precondition(!store.updateAvatar(AvatarCatalogBridge.female, expectedAccount: "reader-A"),
                     "A picker left open by A cannot change B's portrait")
        store.clear()
        precondition(store.profile == nil && ProfileStore(defaults: defaults).profile == nil)
        precondition(!store.updateAvatar(AvatarCatalogBridge.female, expectedAccount: "reader-B"), "A picker cannot recreate a cleared profile")

        profile.avatarId = AvatarCatalogBridge.male
        store.save(profile, backup: false)
        precondition(store.profile?.avatarId == AvatarCatalogBridge.male && store.profile?.name == "Priya Shah")
        for _ in 0..<10 { await Task.yield() }
        precondition(CloudBackup.syncs == 0, "Portrait selection and assignment must respect Android's local-only backup contract")
        print("Profile portrait checks passed: stable migration, persistence, current-profile edits, invalid selection, stale account, cleared profile, name normalization and no cloud writes.")
    }
}
