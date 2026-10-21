import AuthenticationServices
import SwiftUI

/// "Delete account" (Android: the confirmation in ui/profile/ProfileScreen.kt). Names what goes and
/// says plainly that it cannot be undone. An Apple account confirms with Sign in with Apple, which
/// also revokes Apple's token; any other account confirms with one red button.
struct DeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var deleting = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Delete account")
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: -0.3))
                .foregroundStyle(.ink)
            Text("This permanently deletes your Orbitara account, your birth details and natal chart, your saved readings and journal, and your cloud backup. It cannot be undone.")
                .textStyle(.todayBody.size(15, lineHeight: 22))
                .foregroundStyle(.inkSecondary)
                .padding(.top, 12)
            Text("Any active subscription is billed by Apple and is not cancelled by this. Cancel it in Settings > your name > Subscriptions to stop renewals.")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkMuted)
                .padding(.top, 12)
            if let error {
                Text(error)
                    .textStyle(.todayCaption)
                    .foregroundStyle(.red)
                    .padding(.top, 12)
            }

            Spacer(minLength: 24)

            if AuthService.shared.usesApple {
                SignInWithAppleButton(.continue, onRequest: AuthService.shared.prepare) { result in
                    run { await AuthService.shared.deleteAppleAccount(result) }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 54)
                .clipShape(Capsule())
                .disabled(deleting)
                Text("Confirm with Apple to delete your account.")
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            } else {
                Button {
                    run { await AuthService.shared.deleteAccount() }
                } label: {
                    Group {
                        if deleting {
                            ProgressView().tint(.white)
                        } else {
                            Text("Delete forever")
                                .textStyle(OrbitaraTextStyle(face: .sans, weight: .semibold, size: 16, lineHeight: 22, tracking: 0.2))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Color.red, in: Capsule())
                }
                .buttonStyle(.orbitaraPress)
                .disabled(deleting)
            }
            SecondaryPill(title: "Cancel") { dismiss() }
                .disabled(deleting)
                .padding(.top, 12)
        }
        .padding(24)
        .padding(.top, 8)
        .background(Color.canvas.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(deleting)
        .sensoryFeedback(.warning, trigger: deleting) { _, new in new }
    }

    private func run(_ operation: @escaping () async -> DeleteAccountOutcome) {
        guard !deleting else { return }
        deleting = true
        error = nil
        Task {
            let outcome = await operation()
            deleting = false
            switch outcome {
            case .success:
                // Signing out has already emptied the profile, so the app is back at the start.
                dismiss()
            case .requiresRecentLogin:
                error = "For your security, please log out, sign in again, and then delete your account."
            case .cancelled:
                break
            case .failure(let message):
                error = message
            }
        }
    }
}
