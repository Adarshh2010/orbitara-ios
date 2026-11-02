import AuthenticationServices
import SwiftUI

/// Android's SignupScreen and LoginScreen, sharing their wording and account rules.
struct AuthView: View {
    let isSignup: Bool
    let onBack: () -> Void
    let onSuccess: () -> Void
    var onNeedsProfile: () -> Void = {}

    @Environment(ProfileStore.self) private var profiles
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var notice: String?
    @State private var needsRestore = false
    @State private var restoreLease: ProfileSessionLease?

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            OnboardingSky(showPlate: true)
            AuthForm(
                eyebrow: isSignup ? "SECURE PROFILE" : "ORBITARA",
                title: isSignup ? "Save your stars" : "Welcome back",
                subtitle: isSignup
                    ? "Create your private account so your birth chart, readings, and progress stay with you."
                    : "Your chart, readings, questions and streak are where you left them.",
                primaryTitle: needsRestore ? "Try loading my chart again" : isSignup ? "Save my profile and continue" : "Log In",
                isSignup: isSignup,
                isLoading: isLoading,
                error: error,
                notice: notice,
                onBack: onBack,
                onPrimary: signInWithEmail,
                onGoogle: { run { await AuthService.shared.continueWithGoogle(isSignup: isSignup) } },
                onApple: { result in run { await AuthService.shared.completeApple(result, isSignup: isSignup) } }
            ) {
                AuthField(kind: .email, text: $email)
                Hairline().padding(.horizontal, 18)
                AuthField(kind: isSignup ? .newPassword : .password, text: $password, onSubmit: signInWithEmail)
                if !isSignup {
                    Button(action: resetPassword) {
                        Text("Forgot password?")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.gold)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .interactiveDismissDisabled(isLoading || needsRestore)
        .onChange(of: email) { error = nil; notice = nil }
        .onChange(of: password) { error = nil; notice = nil }
    }

    private func signInWithEmail() {
        if needsRestore {
            if let restoreLease { run { .authenticated(restoreLease) } }
            else { error = "Your account changed. Please sign in again."; needsRestore = false }
        } else {
            run {
                if isSignup { return await AuthService.shared.signUp(email: email, password: password) }
                return await AuthService.shared.signIn(email: email, password: password)
            }
        }
    }

    private func run(_ operation: @escaping () async -> AuthOutcome) {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        notice = nil
        Task {
            defer { isLoading = false }
            switch await operation() {
            case .authenticated(let lease):
                guard profiles.isCurrent(lease) else { error = "Your account changed. Please sign in again."; return }
                if isSignup { onSuccess(); return }
                restoreLease = lease
                switch await ProfileRecoveryCoordinator.shared.recover(expected: lease) {
                case .restored:
                    guard profiles.isCurrent(lease) else { return }
                    OnboardingDraft.clear(); onSuccess()
                case .missing:
                    guard profiles.isCurrent(lease) else { return }
                    onNeedsProfile()
                case .failed:
                    needsRestore = true
                    error = "You're signed in, but we couldn't load your chart. Check your connection and try again."
                case .accountChanged, .unconfirmed:
                    error = "Your account changed. Please sign in again."
                }
            case .success: break
            case .cancelled: break
            case .failure(let message): error = message
            }
        }
    }

    private func resetPassword() {
        guard !isLoading else { return }
        guard !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error = "Enter your email address above, then tap Forgot password."
            return
        }
        isLoading = true
        error = nil
        notice = nil
        Task {
            let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
            let result = await AuthService.shared.sendPasswordReset(email: address)
            if case .failure(let message) = result { error = message }
            else { notice = "If an account exists for \(address), a password reset link is on its way. Check your inbox and spam folder." }
            isLoading = false
        }
    }
}
