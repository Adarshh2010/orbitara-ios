import SwiftUI

/// Onboarding until a profile exists, then the main app (Android: Navigation.kt, MainNavigation).
struct RootView: View {
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedOwner = AuthService.shared.accountKey

    var body: some View {
        Group {
            if RemoteConfigStore.shared.current.maintenance {
                MaintenanceView()
            } else if let profile = profiles.profile {
                MainTabView(profile: profile)
                    .transition(.opacity)
            } else if profiles.needsRecovery, profiles.authenticationKind != .signup {
                ProfileRecoveryView()
            } else {
                OnboardingFlow()
                    .transition(.opacity)
            }
        }
        .transaction { if profiles.needsRecovery || displayedOwner != AuthService.shared.accountKey { $0.animation = nil } }
        .onChange(of: AuthService.shared.accountKey) { displayedOwner = AuthService.shared.accountKey }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: profiles.profile == nil)
    }
}
