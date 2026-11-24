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
            } else if AuthService.shared.deletingAccount != nil, !AuthService.shared.isSignedIn {
                // Firebase can remove the user before the erasure reply arrives. Do not let
                // a new guest draft begin while the previous account's cleanup is unfinished.
                ProgressView("Deleting your account…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.canvas.ignoresSafeArea())
            } else if AuthService.shared.showsBlockedCredential, let blocked = AuthService.shared.blockedCredential {
                CachedCredentialRecoveryView(blocked: blocked)
            } else if let profile = profiles.profile {
                MainTabView(profile: profile)
                    .transition(.opacity)
            } else if !profiles.canEnterOnboarding {
                ProfileRecoveryView()
            } else {
                OnboardingFlow()
                    .id(profiles.onboardingScope)
                    .transition(.opacity)
            }
        }
        .transaction {
            if profiles.needsRecovery || displayedOwner != AuthService.shared.accountKey ||
                AuthService.shared.deletingAccount != nil || AuthService.shared.showsBlockedCredential { $0.animation = nil }
        }
        .onChange(of: AuthService.shared.accountKey) { displayedOwner = AuthService.shared.accountKey }
        .task(id: AuthService.shared.blockedCredential?.identity.key) {
            // Also clear old widget/live content when a maintenance page covers recovery.
            guard !Task.isCancelled, let blocked = AuthService.shared.blockedCredential else { return }
            AuthService.shared.clearBlockedCredentialPresentation(blocked)
        }
        // The weekly email is written for the reader's rising sign; keep the backend's copy current.
        .task(id: profiles.profile.map { "\(profiles.lease)|\($0.birthTime)|\($0.latitude ?? 0)" }) {
            guard let profile = profiles.profile else { return }
            await WeeklyEmailPrefs.sync(profile: profile)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: profiles.profile == nil)
    }
}
