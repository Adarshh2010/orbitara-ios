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
                    Button("Forgot password?", action: resetPassword)
                        .textStyle(.todayCaption)
                        .foregroundStyle(.gold)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(18)
                }
            }
        }
        .interactiveDismissDisabled(isLoading || needsRestore)
        .onChange(of: email) { error = nil; notice = nil }
        .onChange(of: password) { error = nil; notice = nil }
    }

    private func signInWithEmail() {
        if needsRestore {
            run { .success }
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
            case .success:
                if isSignup {
                    onSuccess()
                } else if let restored = await CloudBackup.restore() {
                    profiles.save(restored, backup: false)
                    OnboardingDraft.clear()
                    onSuccess()
                } else if CloudBackup.isUploadBlocked {
                    needsRestore = true
                    error = "You're signed in, but we couldn't load your chart. Check your connection and try again."
                } else {
                    // A real account without birth details returns to onboarding. Never invent them.
                    onNeedsProfile()
                }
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
