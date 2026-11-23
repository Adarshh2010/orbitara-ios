import SwiftUI

/// A cached SDK credential is not enough to reopen an account after an erasure attempt.
struct CachedCredentialRecoveryView: View {
    let blocked: AuthService.BlockedCredential
    @Environment(ProfileStore.self) private var profiles
    @State private var showsLogin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow("ORBITARA")
                Text(blocked.reason == .deleted ? "Your account is closed" : "Check your saved sign-in")
                    .textStyle(.heroHeadline.size(36, lineHeight: 42))
                    .foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                Text(message).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                PrimaryPill("Log in") { showsLogin = true }
                if blocked.reason == .unreadable {
                    Button("Try saved sign-in again") { AuthService.shared.retryCachedCredential() }
                        .frame(minHeight: 44)
                }
                Button("Start a new profile") { AuthService.shared.startWithoutCachedCredential() }
                    .frame(minHeight: 44)
            }
            .padding(28).padding(.top, 48)
            .frame(maxWidth: 540, alignment: .leading).frame(maxWidth: .infinity)
            .disabled(profiles.authenticationKind != nil)
        }
        .background(Color.canvas.ignoresSafeArea()).tint(.gold)
        .fullScreenCover(isPresented: $showsLogin) {
            AuthView(isSignup: false, onBack: { showsLogin = false },
                     onSuccess: { showsLogin = false }, onNeedsProfile: { showsLogin = false })
        }
    }

    private var message: String {
        switch blocked.reason {
        case .deleted: "This account was deleted. Its saved sign-in won't reopen it. You can log in to another account or start a new profile."
        case .pendingDeletion: "A previous deletion wasn't confirmed. Sign in again to check your account, or start a new profile."
        case .unreadable: "Your saved sign-in couldn't be checked. Unlock your iPhone and try again, or log in to your account."
        }
    }
}
