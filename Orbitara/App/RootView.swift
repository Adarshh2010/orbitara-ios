import SwiftUI

/// Onboarding until a profile exists, then the main app (Android: Navigation.kt, MainNavigation).
struct RootView: View {
    @Environment(ProfileStore.self) private var profiles

    var body: some View {
        Group {
            if let profile = profiles.profile {
                MainTabView(profile: profile)
                    .transition(.opacity)
            } else {
                OnboardingFlow()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: profiles.profile == nil)
    }
}
