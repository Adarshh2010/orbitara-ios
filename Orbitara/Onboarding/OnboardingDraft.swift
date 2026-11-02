import Foundation

/// An unfinished profile is usable only by its owner, or as an unclaimed device guest draft.
struct OnboardingDraft: Codable {
    var step: OnboardingFlow.Step
    var profile: UserProfile
    var aboutStage: Int
    var owner: String? = nil
    private static let key = "orbitara.onboardingDraft"

    @MainActor static func load() -> OnboardingDraft? { load(identity: AuthService.shared.profileIdentity) }
    @MainActor static func load(identity: ProfileIdentity, defaults: UserDefaults = .standard) -> OnboardingDraft? {
        guard let value = raw(defaults: defaults), value.owner == identity.key || (value.owner == nil && identity.isGuest) else { return nil }
        return value
    }
    @MainActor private static func raw(defaults: UserDefaults) -> OnboardingDraft? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(OnboardingDraft.self, from: $0) }
    }
    @MainActor func save(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
    @MainActor static func claimForSignup(owner: String, source: ProfileIdentity, defaults: UserDefaults = .standard) {
        guard source.isGuest, var value = raw(defaults: defaults), value.owner == source.key || value.owner == nil else { return }
        value.owner = owner; value.save(defaults: defaults)
    }
    @MainActor static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}
