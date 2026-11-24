import AuthenticationServices
import SwiftUI

/// The page both sign-up and log in are built on (Android: ui/auth/AuthScreenComponents.kt,
/// PremiumAuthScaffold), in the onboarding look: a quiet eyebrow, a serif headline, one card with
/// the two fields, one button, then Apple and Google.
struct AuthForm<Fields: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let primaryTitle: String
    let isSignup: Bool
    @Binding var agreed: Bool
    let isLoading: Bool
    let error: String?
    var notice: String?
    var onBack: (() -> Void)?
    let onPrimary: () -> Void
    let onGoogle: () -> Void
    let onApple: (Result<ASAuthorization, Error>) -> Void
    @ViewBuilder var fields: Fields

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focusedBanner: Banner?
    /// Sign-up needs the Terms and Privacy tick (they name the third-party reading service, App Review 5.1.2(i)).
    private var canContinue: Bool { !isLoading && (!isSignup || agreed) }
    private enum Banner: Hashable { case error, notice }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    if let onBack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.inkSecondary)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Back")
                        .disabled(isLoading)
                        .padding(.leading, -12)
                    }
                    Spacer()
                    if isLoading {
                        ProgressView()
                            .tint(.inkSecondary)
                            .transition(.opacity)
                    }
                }
                .frame(height: 44)

                Eyebrow(eyebrow)
                    .padding(.top, 28)
                Text(title)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 40, lineHeight: 44, tracking: -0.5))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 10)
                Text(subtitle)
                    .textStyle(.todayBody.size(15, lineHeight: 22))
                    .foregroundStyle(.inkSecondary)
                    .frame(maxWidth: 340, alignment: .leading)
                    .padding(.top, 12)

                let card = RoundedRectangle(cornerRadius: 24, style: .continuous)
                VStack(spacing: 0) { fields }
                    .disabled(isLoading)
                    .background(Color.card.opacity(colorScheme == .dark ? 0.86 : 0.94), in: card)
                    .overlay(card.strokeBorder(Color.hairline, lineWidth: 1))
                    .padding(.top, 30)

                VStack(spacing: 10) {
                    if let error {
                        AuthBanner(text: error, symbol: "exclamationmark.circle.fill", tint: .red)
                            .accessibilityFocused($focusedBanner, equals: .error)
                    }
                    if let notice {
                        AuthBanner(text: notice, symbol: "envelope.fill", tint: .green)
                            .accessibilityFocused($focusedBanner, equals: .notice)
                    }
                }
                .padding(.top, error == nil && notice == nil ? 0 : 14)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: error)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: notice)

                if isSignup {
                    HStack(alignment: .center, spacing: 6) {
                        Button { agreed.toggle() } label: {
                            Image(systemName: agreed ? "checkmark.square.fill" : "square")
                                .font(.system(size: 20, weight: .regular))
                                .foregroundStyle(agreed ? Color.gold : Color.inkSecondary)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("I agree to the Terms and Privacy Policy, including a weekly email I can unsubscribe from at any time")
                        .accessibilityAddTraits(agreed ? .isSelected : [])
                        .padding(.leading, -12)
                        Text("I agree to the [Terms](https://myorbitara.app/terms.html) and [Privacy Policy](https://myorbitara.app/privacy.html), including a weekly email I can unsubscribe from at any time")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.inkSecondary)
                            .tint(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .disabled(isLoading)
                    .sensoryFeedback(.selection, trigger: agreed)
                    .padding(.top, 14)
                }

                ContinueButton(title: isLoading ? "Please wait…" : primaryTitle, enabled: canContinue, action: onPrimary)
                    .padding(.top, isSignup ? 8 : 22)

                HStack(spacing: 14) {
                    Hairline()
                    Text("or continue with")
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .layoutPriority(1)
                    Hairline()
                }
                .padding(.vertical, 22)

                VStack(spacing: 12) {
                    SignInWithAppleButton(.continue, onRequest: AuthService.shared.prepare, onCompletion: onApple)
                        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                        .frame(height: 54)
                        .clipShape(Capsule())
                        .disabled(!canContinue)
                        .opacity(canContinue || isLoading ? 1 : 0.45)
                    GoogleButton(enabled: canContinue, action: onGoogle)
                }
                if !isSignup {
                    Text("By continuing you agree to the [Terms](https://myorbitara.app/terms.html) and [Privacy Policy](https://myorbitara.app/privacy.html).")
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkMuted)
                        .tint(.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isLoading)
        .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
        .onChange(of: error) { _, value in
            if value != nil { focusedBanner = .error }
            else if focusedBanner == .error { focusedBanner = nil }
        }
        .onChange(of: notice) { _, value in
            if value != nil { focusedBanner = .notice }
            else if focusedBanner == .notice { focusedBanner = nil }
        }
    }
}

/// One field in the auth card: an icon, the text, and for a password the show and hide toggle.
struct AuthField: View {
    enum Kind { case email, newPassword, password }

    let kind: Kind
    @Binding var text: String
    var onSubmit: () -> Void = {}

    @State private var revealed = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: kind == .email ? "envelope" : "lock")
                .font(.system(size: 17))
                .foregroundStyle(.inkSecondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            Group {
                if kind == .email {
                    TextField("", text: $text, prompt: prompt)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .submitLabel(.next)
                } else if revealed {
                    TextField("", text: $text, prompt: prompt)
                        .textContentType(kind == .newPassword ? .newPassword : .password)
                        .submitLabel(.go)
                } else {
                    SecureField("", text: $text, prompt: prompt)
                        .textContentType(kind == .newPassword ? .newPassword : .password)
                        .submitLabel(.go)
                }
            }
            .textStyle(.bodyLarge)
            .foregroundStyle(.ink)
            .tint(.gold)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onSubmit(onSubmit)
            .accessibilityLabel(kind == .email ? "Email address" : kind == .newPassword ? "Create password" : "Password")

            if kind != .email {
                Button {
                    revealed.toggle()
                } label: {
                    Image(systemName: revealed ? "eye.slash" : "eye")
                        .font(.system(size: 15))
                        .foregroundStyle(.inkSecondary)
                        .frame(width: 34, height: 34)
                        .background(Color.canvas.opacity(0.7), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.orbitaraPress)
                .accessibilityLabel(revealed ? "Hide password" : "Show password")
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 58)
    }

    private var prompt: Text {
        let words = switch kind {
        case .email: "Email address"
        case .newPassword: "Create password"
        case .password: "Password"
        }
        return Text(words).foregroundStyle(.inkMuted)
    }
}

/// "Continue with Google": white, with Google's own G, as Google's branding asks.
private struct GoogleButton: View {
    let enabled: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var labelSize: CGFloat = 19

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image("GoogleG")
                    .resizable()
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
                Text("Continue with Google")
                    .font(.system(size: labelSize, weight: .medium))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.12))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(colorScheme == .dark ? .clear : Color.hairline, lineWidth: 1))
        }
        .buttonStyle(.orbitaraPress)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
    }
}

/// An error or a notice under the card.
private struct AuthBanner: View {
    let text: String
    let symbol: String
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .textStyle(.bodySmall.size(14, lineHeight: 19))
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(tint.opacity(0.1), in: shape)
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 0.7))
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
        .accessibilityElement(children: .combine)
    }
}
