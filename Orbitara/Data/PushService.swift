import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseMessaging
import UIKit
import UserNotifications

/// App Check (Android: data/AppCheckProvider.kt): App Attest on a real iPhone, the debug
/// provider in debug builds. The backend checks the token in monitor mode today; enforcement is
/// a server switch (APPCHECK_REQUIRED) once both apps send it.
enum AppCheckSetup {
    /// Must run before FirebaseApp.configure().
    static func install() {
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(AttestFactory())
        #endif
    }

    /// The token every backend call carries in X-Firebase-AppCheck, or nil when unavailable.
    static func token() async -> String? {
        try? await AppCheck.appCheck().token(forcingRefresh: false).token
    }

    /// A single-use token for calls that spend money (Android sends it on /ask), so a captured
    /// request cannot be replayed.
    static func limitedUseToken() async -> String? {
        try? await AppCheck.appCheck().limitedUseToken().token
    }

    private final class AttestFactory: NSObject, AppCheckProviderFactory {
        func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
            AppAttestProvider(app: app)
        }
    }
}

/// Push through Firebase Cloud Messaging and APNs (Android: notifications/FCMManager.kt and
/// MyFirebaseMessagingService.kt). The device token goes to users/{uid}.fcmToken, as Android
/// writes it, so the same server campaigns reach both phones. A tapped message with a question
/// opens Ask with it filled in.
final class PushService: NSObject, UIApplicationDelegate, MessagingDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self
        Task { await Self.registerIfAllowed() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }

    /// Registers with APNs once the reader has allowed notifications (onboarding asks).
    static func registerIfAllowed() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
    }

    /// Sends the current token up for the signed-in account (after sign-in, or a new token).
    static func uploadToken() {
        guard let user = Auth.auth().currentUser, !user.isAnonymous else { return }
        Messaging.messaging().token { token, _ in
            guard let token, !token.isEmpty else { return }
            Firestore.firestore().collection("users").document(user.uid).setData(
                ["fcmToken": token, "lastTokenUpdate": FieldValue.serverTimestamp()], merge: true
            )
        }
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in Self.uploadToken() }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let question = (info["auto_ask_question"] as? String) ?? (info["extra_auto_ask_question"] as? String)
        await MainActor.run {
            if let question, !question.trimmingCharacters(in: .whitespaces).isEmpty {
                AppRouter.shared.ask(question)
            } else {
                AppRouter.shared.tab = .home
            }
        }
    }
}
