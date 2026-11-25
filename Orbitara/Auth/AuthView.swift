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
    @State private var useExistingAccount = false
    @State private var agreed = false
    private var createsAccount: Bool { isSignup && !useExistingAccount }

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            OnboardingSky(showPlate: true)
            AuthForm(
                eyebrow: createsAccount ? "YOUR ACCOUNT" : "ORBITARA",
                title: createsAccount ? "Keep your sky" : "Welcome back",
                subtitle: createsAccount
                    ? "Your chart, your readings and your questions, saved to an account that is yours alone."
                    : "Your chart, readings, questions and streak are where you left them.",
                primaryTitle: needsRestore ? "Try loading my chart again" : createsAccount ? "Save my profile and continue" : "Log in",
                isSignup: createsAccount,
                agreed: $agreed,
                isLoading: isLoading,
                error: error,
                notice: notice,
                onBack: onBack,
                onPrimary: signInWithEmail,
                onGoogle: { run { await AuthService.shared.continueWithGoogle(isSignup: createsAccount) } },
                onApple: { result in run { await AuthService.shared.completeApple(result, isSignup: createsAccount) } }
            ) {
                AuthField(kind: .email, text: $email)
                AuthField(kind: createsAccount ? .newPassword : .password, text: $password, onSubmit: signInWithEmail)
                if !createsAccount {
                    Button(action: resetPassword) {
                        Text("Forgot password?")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.gold)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if isSignup && !needsRestore {
                    Button(useExistingAccount ? "Back to account creation" : "Already have an account? Log in") {
                        useExistingAccount.toggle()
                        password = ""
                        error = nil
                        notice = nil
                    }
                    .buttonStyle(.plain)
                    .textStyle(.todayCaption)
                    .foregroundStyle(.gold)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
        }
        .interactiveDismissDisabled(isLoading || needsRestore)
        .onChange(of: email) { error = nil; notice = nil }
        .onChange(of: password) { error = nil; notice = nil }
    }

    private func signInWithEmail() {
        guard !createsAccount || agreed else { return }
        if needsRestore {
            if let restoreLease { run { .authenticated(restoreLease) } }
            else { error = "Your account changed. Please sign in again."; needsRestore = false }
        } else {
            run {
                if createsAccount { return await AuthService.shared.signUp(email: email, password: password) }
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
                if createsAccount { onSuccess(); return }
                restoreLease = lease
                switch await ProfileRecoveryCoordinator.shared.recover(expected: lease) {
                case .restored:
                    guard profiles.isCurrent(lease) else { return }
                    OnboardingDraft.clear(); onSuccess()
                case .needsProfile:
                    guard profiles.isCurrent(lease) else { return }
                    onNeedsProfile()
                case .missing:
                    guard profiles.isCurrent(lease) else { return }
                    onSuccess() // Root keeps the signed-in reader on profile recovery.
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
