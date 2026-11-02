import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn
import Observation
import UIKit

/// How a sign-in attempt ended (Android: data/AuthResult).
enum AuthOutcome: Equatable {
    case success
    case authenticated(ProfileSessionLease)
    case cancelled
    case failure(String)
}

/// How an account deletion ended (Android: DeleteAccountResult).
enum DeleteAccountOutcome: Equatable {
    case success
    /// Firebase wants a fresh sign-in before it deletes; the reader signs in again and retries.
    case requiresRecentLogin
    /// The reader closed the Sign in with Apple sheet; nothing was deleted.
    case cancelled
    case failure(String)
}

/// Accounts (Android: data/AuthManager.kt and FirebaseAuthTokenProvider.kt), on the same Firebase
/// project, so one Orbitara account opens on both phones.
///
/// Before sign-up the reader holds an anonymous Firebase session, which is what the backend's
/// free questions are counted against. Sign-up links that session, so the questions already used
/// carry over. Log in never links: it opens the existing account. Every rule that decides between
/// "log in" and "sign up" is Android's, with Sign in with Apple held to the same rules as Google.
@Observable
final class AuthService {
    static let shared = AuthService()

    /// The Firebase user, anonymous until the reader signs up or logs in.
    private(set) var user: User?
    private var identitySnapshot = ProfileIdentity.local
    var profileIdentity: ProfileIdentity { identitySnapshot }

    /// True for a real account; an anonymous session does not count.
    var isSignedIn: Bool { user != nil && !identitySnapshot.isGuest }

    /// The account's email, when it has one (an Apple account may hide it behind a relay).
    var email: String? { user?.email }
    var emailVerified: Bool { user?.isEmailVerified == true }

    /// True when the account signs in with Apple; deleting it then takes a fresh Apple sign-in.
    var usesApple: Bool { user?.providerData.contains { $0.providerID == "apple.com" } == true }

    /// The key per-account preferences are stored under ("local" when signed out, as on Android).
    var accountKey: String { identitySnapshot.key }

    @ObservationIgnored private var listener: AuthStateDidChangeListenerHandle?
    /// The raw nonce for the Sign in with Apple request in flight; Apple only sees its hash.
    @ObservationIgnored private var appleNonce: String?
    @ObservationIgnored private let deletion = AccountDeletionFlow()

    private init() {
        user = Auth.auth().currentUser
        identitySnapshot = ProfileIdentity(key: user?.uid ?? "local", isGuest: user?.isAnonymous ?? true)
        listener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            MainActor.assumeIsolated { self?.acceptUser(user) }
        }
    }

    /// Both the Auth listener and sign-in completion can publish first. Apply transitions once.
    private func acceptUser(_ value: User?) {
        let previous = identitySnapshot
        let next = ProfileIdentity(key: value?.uid ?? "local", isGuest: value?.isAnonymous ?? true)
        if previous != next {
            ProfileStore.shared.identityChanged(from: previous, to: next)
            AdminPreviewStore.shared.reset()
            JournalCloudBridge.shared.cancel()
            AppRouter.shared.cancelAutomaticSend()
        }
        if previous.key != next.key {
            WidgetBridge.clear()
            SkyLiveBridge.shared.clear(owner: previous.key)
            if previous.key != "local" { PushService.revokeRegistration(owner: previous.key) }
        }
        identitySnapshot = next
        user = value
    }

    // MARK: Email

    func signIn(email: String, password: String) async -> AuthOutcome {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty else { return .failure("Please enter both your email and password.") }
        guard Self.looksLikeEmail(email) else { return .failure(Self.badEmail) }
        let profiles = ProfileStore.shared, auth = Auth.auth()
        guard let attempt = profiles.beginAuthentication(.login) else { return .failure("Another sign-in is still finishing. Please try again in a moment.") }
        defer { acceptUser(auth.currentUser); profiles.finishAuthentication(attempt, succeeded: false) }
        do {
            let result = try await auth.signIn(withEmail: email, password: password)
            guard auth.currentUser?.uid == result.user.uid else { return .failure("Your account changed. Please try signing in again.") }
            onAuthenticated()
            guard profiles.finishAuthentication(attempt, succeeded: true) else { return .failure("Your account changed. Please try signing in again.") }
            Telemetry.shared.record(.authentication(.email, signup: false))
            return .authenticated(profiles.lease)
        } catch { return .failure(Self.describeEmailError(error, isSignup: false)) }
    }

    func signUp(email: String, password: String) async -> AuthOutcome {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty else { return .failure("Please enter both your email and password.") }
        guard Self.looksLikeEmail(email) else { return .failure(Self.badEmail) }
        guard password.count >= 6 else { return .failure("Please choose a stronger password with at least 6 characters.") }
        let profiles = ProfileStore.shared, auth = Auth.auth()
        guard let attempt = profiles.beginAuthentication(.signup) else { return .failure("Another sign-in is still finishing. Please try again in a moment.") }
        defer { acceptUser(auth.currentUser); profiles.finishAuthentication(attempt, succeeded: false) }
        do {
            let result: AuthDataResult
            if let anonymous = auth.currentUser, anonymous.isAnonymous {
                result = try await anonymous.link(with: EmailAuthProvider.credential(withEmail: email, password: password))
            } else { result = try await auth.createUser(withEmail: email, password: password) }
            guard auth.currentUser?.uid == result.user.uid else { return .failure("Your account changed. Please try signing up again.") }
            onAuthenticated()
            guard profiles.finishAuthentication(attempt, succeeded: true, createdAccount: true) else { return .failure("Your account changed. Please try signing up again.") }
            OnboardingDraft.claimForSignup(owner: result.user.uid, source: attempt.initialIdentity)
            Telemetry.shared.record(.authentication(.email, signup: true))
            return .authenticated(profiles.lease)
        } catch { return .failure(Self.describeEmailError(error, isSignup: true)) }
    }

    /// Keep registered and unknown addresses indistinguishable, but report transport failures
    /// so an offline reader is not told an email is on its way.
    func sendPasswordReset(email: String) async -> AuthOutcome {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return .failure("Please enter your email address first.") }
        guard Self.looksLikeEmail(email) else { return .failure(Self.badEmail) }
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email)
            return .success
        } catch {
            switch Self.code(of: error) {
            case .userNotFound: return .success
            case .networkError:
                return .failure("We couldn't send the reset email. Check your connection and try again.")
            case .tooManyRequests:
                return .failure("Too many attempts. Please wait a minute and try again.")
            default:
                return .failure("We couldn't send the reset email just now. Please try again.")
            }
        }
    }

    // MARK: Google

    func continueWithGoogle(isSignup: Bool) async -> AuthOutcome {
        guard let presenter = Self.topViewController() else { return .failure(Provider.google.genericError) }
        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        } catch {
            let ns = error as NSError
            if ns.domain == kGIDSignInErrorDomain, ns.code == GIDSignInError.Code.canceled.rawValue { return .cancelled }
            return .failure(Provider.google.genericError)
        }
        guard let idToken = result.user.idToken?.tokenString else { return .failure(Provider.google.genericError) }
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
        return await finishFederated(credential, provider: .google, isSignup: isSignup)
    }

    // MARK: Apple

    /// Fills in a Sign in with Apple request: name and email, and the hashed nonce Firebase checks.
    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonce()
        appleNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    func completeApple(_ result: Result<ASAuthorization, Error>, isSignup: Bool) async -> AuthOutcome {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return .cancelled }
            return .failure(Provider.apple.genericError)
        case .success(let authorization):
            guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = apple.identityToken, let token = String(data: data, encoding: .utf8),
                  let nonce = appleNonce
            else { return .failure(Provider.apple.genericError) }
            appleNonce = nil
            let credential = OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: apple.fullName)
            return await finishFederated(credential, provider: .apple, isSignup: isSignup)
        }
    }

    // MARK: Session

    /// Signs out and forgets this reader on this phone (Android: AuthManager.logout).
    func signOut() -> AuthOutcome {
        do {
            let result = try AccountSignOutFlow.run(expectedAccount: accountKey,
                currentAccount: { Auth.auth().currentUser?.uid },
                signOut: { try Auth.auth().signOut() },
                clearLocal: { self.endSession(uid: $0) })
            switch result {
            case .success: return .success
            case .accountChanged:
                return .failure("Your account changed. Check the account shown in Profile before logging out.")
            }
        } catch {
            return .failure("We couldn't log you out. Your account is still open on this iPhone. Please try again.")
        }
    }

    private func clearAccountFiles(uid: String) {
        SkyLiveBridge.shared.clear(owner: uid)
        Telemetry.shared.clear(owner: uid)
        ChartCacheBridge.shared.clear(owner: uid)
        TarotDailyStore.shared.clear(uid: uid)
        EngagementStore.shared.clearAccount(uid: uid)
        ReadingRecordStore.shared.clear(uid: uid)
        LibraryProgressStore.shared.clear(uid: uid)
        PalmSessionStore.clear(uid: uid)
        ReportArchive.clear(uid: uid)
    }

    private func endSession(uid: String) {
        AdminPreviewStore.shared.reset()
        JournalCloudBridge.shared.cancel()
        PushService.revokeRegistration(owner: uid)
        AppRouter.shared.resetForSignOut()
        // Invalidate model/store guards synchronously, before the asynchronous Auth callback.
        user = nil
        identitySnapshot = .local
        ReferralStore.shared.signedOut()
        clearAccountFiles(uid: uid)
        ReadingRecordStore.shared.clear(uid: "local")
        LibraryProgressStore.shared.clear(uid: "local")
        ChartCacheBridge.shared.clear(owner: "local")
        SkyLiveBridge.shared.clear(owner: "local")
        ProfileStore.shared.clear()
        JournalStore.shared.detach(owner: uid)
        WidgetBridge.clear()
        StreakStore.shared.clear()
        YourPersonStore.shared.clear()
        Task {
            // Logout is queued; a new sign-in may have completed before this task starts.
            guard self.user == nil || self.accountKey == uid else { return }
            await PurchaseService.shared.signOut()
        }
        OnboardingDraft.clear()
        CloudBackup.clearSyncState()
        SkyRotation.onSignedOut()
        GIDSignIn.sharedInstance.signOut()
    }

    /// Erases the account and everything stored against it (Android: AuthManager.deleteAccount).
    /// Apple's token is revoked first, cloud data and Auth next, and local data last, only once
    /// the account is really gone. For an Apple account, pass the authorization code from a fresh
    /// Sign in with Apple so Apple's token is revoked too (App Store guideline 5.1.1(v)).
    func deleteAccount(appleAuthorizationCode: String? = nil) async -> DeleteAccountOutcome {
        guard let uid = Auth.auth().currentUser?.uid else { return .failure("You're already signed out.") }
        return await deleteAccount(expectedAccount: uid, appleAuthorizationCode: appleAuthorizationCode)
    }

    private func deleteAccount(expectedAccount: String, appleAuthorizationCode: String?) async -> DeleteAccountOutcome {
        guard let user = Auth.auth().currentUser, !user.isAnonymous else { return .failure("You're already signed out.") }
        guard user.uid == expectedAccount else { return .failure("Your account changed. Sign back in to the account you want to delete.") }
        let journalToken = JournalCloudBridge.shared.suspend(owner: user.uid)
        var cloudErased = false
        defer {
            // A legacy backend may erase cloud data before Firebase asks for a recent login.
            // Do not immediately upload the same journal again while that deletion is unfinished.
            if !cloudErased { JournalCloudBridge.shared.resume(owner: user.uid, token: journalToken) }
        }
        do {
            let outcome = try await deletion.run(uid: user.uid,
                currentAccount: { Auth.auth().currentUser?.uid },
                eraseCloud: {
                    let receipt = await BackendClient.deleteAccountData(expectedAccount: $0)
                    if receipt != nil { cloudErased = true }
                    return receipt
                },
                revokeApple: {
                    if let code = appleAuthorizationCode {
                        try await Auth.auth().revokeToken(withAuthorizationCode: code)
                    }
                }, deleteIdentity: { try await user.delete() },
                eraseLocal: { uid in
                    JournalStore.shared.clear(owner: uid)
                    DailyPracticeStore.shared.clearAccount(uid: uid)
                    self.clearAccountFiles(uid: uid)
                    ReferralStore.shared.clearAccount(uid: uid)
                    RemoteConfigStore.shared.clearAccount(uid: uid)
                    PurchaseService.shared.clearAccount(uid: uid)
                }, endSession: { uid in
                    // Here deletion has already succeeded, so local erasure must proceed even
                    // if the SDK cannot remove its cached credential from the Keychain.
                    try? Auth.auth().signOut()
                    self.endSession(uid: uid)
                })
            switch outcome {
            case .success:
                JournalCloudBridge.shared.completedErasure(owner: user.uid)
                return .success
            case .inProgress: return .failure("Your account is already being deleted. Please wait.")
            case .accountChanged: return .failure("Your account changed. Sign back in to the account you want to delete.")
            case .cloudUnavailable: return .failure("We couldn't erase your cloud data. Check your connection and try again.")
            }
        } catch {
            if Self.code(of: error) == .requiresRecentLogin { return .requiresRecentLogin }
            return .failure("We couldn't delete your account. Please try again.")
        }
    }

    /// Deletes an Apple account after a fresh Sign in with Apple: that sign-in re-confirms the
    /// reader (so Firebase never refuses for want of a recent login) and gives the code that
    /// revokes Apple's token, which App Review requires when an Apple account is deleted.
    func deleteAppleAccount(_ result: Result<ASAuthorization, Error>) async -> DeleteAccountOutcome {
        let failed = DeleteAccountOutcome.failure("We couldn't confirm it's you with Apple. Please try again.")
        switch result {
        case .failure(let error):
            return (error as? ASAuthorizationError)?.code == .canceled ? .cancelled : failed
        case .success(let authorization):
            guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = apple.identityToken, let token = String(data: tokenData, encoding: .utf8),
                  let codeData = apple.authorizationCode, let code = String(data: codeData, encoding: .utf8),
                  let nonce = appleNonce, let user = Auth.auth().currentUser
            else { return failed }
            appleNonce = nil
            do {
                _ = try await user.reauthenticate(with: OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: nil))
            } catch {
                return failed
            }
            return await deleteAccount(expectedAccount: user.uid, appleAuthorizationCode: code)
        }
    }

    /// An ID token for the backend, signing in anonymously first when nobody is signed in. Nil
    /// when that fails (no network, anonymous sign-in off); callers fall back rather than crash.
    /// A failed refresh is retried once, forced, after a short pause.
    func idToken() async -> String? {
        guard let user = await ensureUser() else { return nil }
        if let token = try? await user.getIDToken(), !token.isEmpty { return token }
        try? await Task.sleep(for: .milliseconds(700))
        return try? await user.getIDToken(forcingRefresh: true)
    }

    /// Forces a new ID token, for a request the server refused as expired.
    func forceRefresh() async -> Bool {
        (try? await Auth.auth().currentUser?.getIDToken(forcingRefresh: true)) != nil
    }

    private func ensureUser() async -> User? {
        if let user = Auth.auth().currentUser { return user }
        guard let created = try? await Auth.auth().signInAnonymously().user else { return nil }
        acceptUser(created)
        return created
    }

    /// After any successful sign-in: the identity mirror on users/{uid} that the Control Center
    /// reads (Android: onAuthenticated), with only the keys the Firestore rules let a client write.
    private func onAuthenticated() {
        guard let user = Auth.auth().currentUser else { return }
        acceptUser(user)
        var data: [String: Any] = [
            "uid": user.uid,
            "userId": user.uid,
            "email": user.email ?? "",
            "lastActiveAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp(),
        ]
        if let name = user.displayName, !name.isEmpty { data["name"] = String(name.prefix(120)) }
        Firestore.firestore().collection("users").document(user.uid).setData(data, merge: true)
    }

    // MARK: Google and Apple

    private enum Provider {
        case google, apple

        var name: String { self == .google ? "Google" : "Apple" }

        var genericError: String { "We couldn't finish signing you in with \(name). Please try again in a moment." }

        var alreadyRegistered: String {
            "This \(name) account is already registered with Orbitara. Log in instead to open your account."
        }

        var noAccount: String {
            "There's no Orbitara account for this \(name) account yet. Go back and slide to begin to create yours; it only takes a minute."
        }
    }

    /// Android's firebaseSignInWithGoogleToken, for Google and Apple alike. Log in never links the
    /// anonymous session (that would quietly turn a new identity into an Orbitara account) and
    /// never keeps an account it just created. Sign-up links, and never walks into an existing
    /// account under the birth details just typed for a new one.
    private func finishFederated(_ credential: AuthCredential, provider: Provider, isSignup: Bool) async -> AuthOutcome {
        let auth = Auth.auth(), profiles = ProfileStore.shared
        guard let attempt = profiles.beginAuthentication(isSignup ? .signup : .login) else {
            return .failure("Another sign-in is still finishing. Please try again in a moment.")
        }
        defer { acceptUser(auth.currentUser); profiles.finishAuthentication(attempt, succeeded: false) }
        do {
            let isNew: Bool
            let result: AuthDataResult
            if isSignup, let anonymous = auth.currentUser, anonymous.isAnonymous {
                do {
                    result = try await anonymous.link(with: credential)
                    // A link only succeeds for an identity no account holds yet.
                    isNew = true
                } catch where Self.code(of: error) == .credentialAlreadyInUse {
                    if provider == .google { GIDSignIn.sharedInstance.signOut() }
                    return .failure(provider.alreadyRegistered)
                }
            } else {
                result = try await auth.signIn(with: credential)
                isNew = result.additionalUserInfo?.isNewUser == true
            }

            guard auth.currentUser?.uid == result.user.uid else { return .failure("Your account changed. Please try signing in again.") }
            if !isSignup, isNew {
                // Only ever the empty record Firebase made a moment ago for this attempt.
                try? await result.user.delete()
                if auth.currentUser?.uid == result.user.uid { try? auth.signOut() }
                if provider == .google { GIDSignIn.sharedInstance.signOut() }
                return .failure(provider.noAccount)
            }
            if isSignup, !isNew {
                try? auth.signOut()
                if provider == .google { GIDSignIn.sharedInstance.signOut() }
                return .failure(provider.alreadyRegistered)
            }
            onAuthenticated()
            guard profiles.finishAuthentication(attempt, succeeded: true, createdAccount: isSignup && isNew) else {
                return .failure("Your account changed. Please try signing in again.")
            }
            if isSignup { OnboardingDraft.claimForSignup(owner: result.user.uid, source: attempt.initialIdentity) }
            Telemetry.shared.record(.authentication(provider == .google ? .google : .apple, signup: isSignup))
            return .authenticated(profiles.lease)
        } catch {
            switch Self.code(of: error) {
            case .accountExistsWithDifferentCredential, .emailAlreadyInUse, .credentialAlreadyInUse:
                return .failure("This email is already registered with a password. Please log in with your email and password.")
            case .networkError:
                return .failure("Network issue during \(provider.name) Sign-In. Please check your connection and try again.")
            case .operationNotAllowed:
                return .failure("\(provider.name) sign-in is not enabled for this app. Please use email instead.")
            case .userDisabled:
                return .failure("This account has been disabled. Please contact support.")
            default:
                return .failure(provider.genericError)
            }
        }
    }

    // MARK: Errors

    private static let badEmail = "That email doesn't look quite right. Please check it and try again."

    private static func code(of error: Error) -> AuthErrorCode? {
        let ns = error as NSError
        guard ns.domain == AuthErrorDomain else { return nil }
        return AuthErrorCode(rawValue: ns.code)
    }

    private static func describeEmailError(_ error: Error, isSignup: Bool) -> String {
        switch code(of: error) {
        case .networkError:
            "Network issue. Please check your connection and try again."
        case .tooManyRequests:
            "Too many attempts. Please wait a minute and try again."
        case .emailAlreadyInUse, .credentialAlreadyInUse:
            "An account with this email already exists. Please log in instead."
        case .weakPassword:
            "Please choose a stronger password with at least 6 characters."
        case .userDisabled:
            "This account has been disabled. Please contact support."
        case .userNotFound where !isSignup:
            "We couldn't find an Orbitara account with that email. New here? Go back and slide to begin."
        case .wrongPassword where !isSignup, .invalidCredential where !isSignup:
            "That email and password don't match. If you joined with Google or Apple, use that button instead."
        case .invalidEmail, .invalidCredential:
            badEmail
        default:
            "That didn't go through. Try again in a moment."
        }
    }

    private static func looksLikeEmail(_ email: String) -> Bool {
        email.wholeMatch(of: /[A-Za-z0-9._%+'\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}/) != nil
    }

    // MARK: Helpers

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0 ..< length).map { _ in charset[Int(generator.next(upperBound: UInt32(charset.count)))] })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
