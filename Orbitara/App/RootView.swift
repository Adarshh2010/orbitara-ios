import SwiftUI

/// Onboarding until a profile exists, then the main app (Android: Navigation.kt, MainNavigation).
struct RootView: View {
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if RemoteConfigStore.shared.current.maintenance {
                MaintenanceView()
            } else if let profile = profiles.profile {
                MainTabView(profile: profile)
                    .transition(.opacity)
            } else {
                OnboardingFlow()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: profiles.profile == nil)
    }
}
