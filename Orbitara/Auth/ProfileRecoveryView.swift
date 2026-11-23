import SwiftUI

/// Recovery belongs to the root, so a login sheet being replaced cannot lose its retry state.
struct ProfileRecoveryView: View {
    @Environment(ProfileStore.self) private var profiles
    @State private var error: String?
    @State private var showsLogin = false
    @State private var startsOver = false
    @AccessibilityFocusState private var focusesMessage: Bool
    private struct RequestKey: Equatable { let lease: ProfileSessionLease; let allowed: Bool }
    private var automatic: Bool { profiles.authenticationKind == nil && [.waiting, .loading].contains(profiles.recoveryPhase) }

    var body: some View {
        let lease = profiles.lease
        let phase = profiles.recoveryPhase
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow("ORBITARA")
                Text(title(phase))
                    .textStyle(.heroHeadline.size(36, lineHeight: 42)).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                Text(message(phase)).textStyle(.todayBody).foregroundStyle(.inkSecondary).accessibilityFocused($focusesMessage)
                if let email = AuthService.shared.email { Text(email).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                if automatic || profiles.authenticationKind != nil {
                    ProgressView("Loading your account…").frame(minHeight: 44)
                } else if phase == .failed || phase == .profileMissing {
                    PrimaryPill("Try loading my chart again") {
                        Task { _ = await ProfileRecoveryCoordinator.shared.recover(expected: lease) }
                    }
                    if let support = URL(string: "mailto:support@myorbitara.app") {
                        Link("Contact support", destination: support).frame(minHeight: 44)
                    }
                } else if phase == .unconfirmed {
                    PrimaryPill("Continue with this account") {
                        guard profiles.isCurrent(lease) else { return }
                        profiles.allowCurrentAccountRecovery()
                    }
                } else if phase == .localUnavailable {
                    PrimaryPill("Try opening my saved chart") { profiles.retryLocalRecord() }
                    Button("Log in to restore my chart") { showsLogin = true }.frame(minHeight: 44)
                    Button("Start a new profile", role: .destructive) { startsOver = true }.frame(minHeight: 44)
                }
                if AuthService.shared.isSignedIn, profiles.authenticationKind == nil {
                    Button("Sign out") {
                        guard profiles.isCurrent(lease) else { return }
                        if case .failure(let text) = AuthService.shared.signOut() { error = text; focusesMessage = true }
                    }.frame(minHeight: 44)
                }
                if let error { Text(error).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
            }
            .padding(28).padding(.top, 48).frame(maxWidth: 540, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea()).tint(.gold)
        .task(id: RequestKey(lease: lease, allowed: automatic)) {
            guard automatic else { return }
            _ = await ProfileRecoveryCoordinator.shared.recover(expected: lease)
        }
        .onChange(of: phase) { focusesMessage = [.failed, .unconfirmed, .profileMissing, .localUnavailable].contains(phase) }
        .onChange(of: lease) { error = nil; showsLogin = false }
        .fullScreenCover(isPresented: $showsLogin) {
            AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false }, onNeedsProfile: { showsLogin = false })
        }
        .confirmationDialog("Start a new profile on this iPhone?", isPresented: $startsOver, titleVisibility: .visible) {
            Button("Remove the local copy and start again", role: .destructive) {
                guard profiles.isCurrent(lease) else { return }
                profiles.clear(); OnboardingDraft.clear()
            }
        } message: { Text("Your current saved profile cannot be read. Starting again removes that local copy.") }
    }
    private func title(_ phase: ProfileRecoveryPhase) -> String {
        switch phase {
        case .unconfirmed: "Check your account"
        case .profileMissing, .failed: "Couldn’t load your saved chart"
        case .localUnavailable: "Let's find your chart"
        default: "Your chart is on its way"
        }
    }
    private func message(_ phase: ProfileRecoveryPhase) -> String {
        switch phase {
        case .unconfirmed: "Sign-in didn't finish as expected. You can load the account shown here, or sign out and try another account."
        case .failed: "We couldn’t restore the birth details for this account. Check your connection and try again, or contact support if the problem continues."
        case .profileMissing: "We couldn’t find birth details for this account. If you used another sign-in method before, sign out and try that method. If this is the right account, contact support for help finding your profile."
        case .localUnavailable: "Your saved profile couldn't be opened. Try again, or log in to restore your account."
        default: "We're loading the birth details saved to this account."
        }
    }
}
