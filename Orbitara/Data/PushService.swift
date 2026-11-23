import CryptoKit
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
/// writes it, so the same server campaigns can target either phone. A tapped question is a draft;
/// supported app destinations use the same safe router as app links.
final class PushService: NSObject, UIApplicationDelegate, MessagingDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Self.lifecycle.start()
        let savedOwner = UserDefaults.standard.string(forKey: Self.ownerKey)
        if !AuthService.shared.isSignedIn || savedOwner != Self.ownerTag(AuthService.shared.accountKey) {
            Self.revokeRegistration(owner: nil, immediately: false)
        }
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self
        Task { await Self.synchronize() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        guard AuthService.shared.isSignedIn, !Self.lifecycle.requiresRevocation else {
            application.unregisterForRemoteNotifications()
            return
        }
        Messaging.messaging().apnsToken = deviceToken
        Task { await Self.registration.refresh() }
    }

    private static let pendingKey = "orbitara.push.revocationPending"
    private static let ownerKey = "orbitara.push.registeredOwnerTag"
    private static func ownerTag(_ owner: String) -> String {
        SHA256.hash(data: Data(owner.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private static var lastKnownToken: String?
    private static var callbackGeneration = UUID()
    private static let lifecycle: PushTokenLifecycle = PushTokenLifecycle(
        pending: UserDefaults.standard.bool(forKey: pendingKey),
        persist: { UserDefaults.standard.set($0, forKey: pendingKey) },
        automatic: { Messaging.messaging().isAutoInitEnabled = $0 },
        lookup: {
            let value: String? = await withCheckedContinuation { continuation in
                Messaging.messaging().token { value, _ in continuation.resume(returning: value) }
            }
            if !lifecycle.requiresRevocation { lastKnownToken = value }
            return value
        }, delete: {
            // Unlike deleteToken, deleteData also succeeds when no check-in/token exists yet.
            await withCheckedContinuation { continuation in
                Messaging.messaging().deleteData { error in continuation.resume(returning: error == nil) }
            }
        })

    /// Keep token mode while the existing server stores FCM registration tokens, not installation IDs.
    private static let registration = PushRegistrationStore(owner: {
        guard let user = Auth.auth().currentUser, !user.isAnonymous,
              AuthService.shared.isSignedIn, AuthService.shared.accountKey == user.uid else { return nil }
        return user.uid
    }, permission: {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let allowed = status == .authorized || status == .provisional
        if !allowed { lifecycle.pause() }
        return allowed
    }, token: {
        await lifecycle.token()
    }, upload: { owner, token in
        guard let user = Auth.auth().currentUser, user.uid == owner, !user.isAnonymous,
              AuthService.shared.accountKey == owner, AuthService.shared.isSignedIn else { return }
        let epoch = callbackGeneration
        do {
            try await Firestore.firestore().collection("users").document(owner).setData(
                ["fcmToken": token, "lastTokenUpdate": FieldValue.serverTimestamp()], merge: true)
            guard epoch == callbackGeneration, !lifecycle.requiresRevocation,
                  Auth.auth().currentUser?.uid == owner, AuthService.shared.accountKey == owner else { return }
            UserDefaults.standard.set(ownerTag(owner), forKey: ownerKey)
        } catch { }
    }, prepare: { await lifecycle.prepare() }, activate: {
        if !UIApplication.shared.isRegisteredForRemoteNotifications { UIApplication.shared.registerForRemoteNotifications() }
        lifecycle.activate()
    }, providedIsCurrent: { !lifecycle.requiresRevocation && lastKnownToken == $0 })

    static func synchronize() async {
        await registration.refresh()
    }

    static func cancelRegistration() { registration.cancel() }

    /// Called synchronously before publishing logout/account transfer. New registration waits.
    static func revokeRegistration(owner: String?, immediately: Bool = true) {
        let token = lastKnownToken
        lastKnownToken = nil
        UserDefaults.standard.removeObject(forKey: ownerKey)
        callbackGeneration = UUID()
        registration.cancel()
        lifecycle.revoke(immediately: immediately)
        UIApplication.shared.unregisterForRemoteNotifications()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        DailyReminders.cancelAll()
        // A server field may already belong to another device. Remove only our own token.
        if let owner, let token,
           let user = Auth.auth().currentUser, user.uid == owner, !user.isAnonymous,
           AuthService.shared.accountKey == owner {
            let reference = Firestore.firestore().collection("users").document(owner)
            Firestore.firestore().runTransaction({ transaction, errorPointer -> Any? in
                do {
                    let document = try transaction.getDocument(reference)
                    if document.get("fcmToken") as? String == token {
                        transaction.updateData(["fcmToken": FieldValue.delete(), "lastTokenUpdate": FieldValue.serverTimestamp()], forDocument: reference)
                    }
                } catch { errorPointer?.pointee = error as NSError }
                return nil
            }, completion: { _, _ in })
        }
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        // The resolved SDK delivers this callback on the main queue. A fallback lookup avoids
        // trusting a stale supplied token if a future SDK changes that execution contract.
        guard Thread.isMainThread else {
            Task { @MainActor in await Self.registration.refresh() }
            return
        }
        MainActor.assumeIsolated {
            guard !Self.lifecycle.requiresRevocation else { return }
            Self.lastKnownToken = fcmToken
            let ticket = Self.callbackGeneration
            Task { @MainActor in
                guard ticket == Self.callbackGeneration, !Self.lifecycle.requiresRevocation else { return }
                await Self.registration.refresh(providedToken: fcmToken)
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let remote = notification.request.trigger is UNPushNotificationTrigger
        let id = notification.request.identifier
        if !remote, id.hasPrefix(DailyLoopReceipt.prefix) { return [] }
        let attribution = NotificationAttribution(userInfo: notification.request.content.userInfo,
            requestIdentifier: notification.request.identifier, remote: remote)
        let deliveredAt = notification.date
        return await MainActor.run {
            guard ProfileStore.shared.profile != nil,
                  !remote || (AuthService.shared.isSignedIn && !Self.lifecycle.requiresRevocation) else { return [] }
            if !remote, DailyReminders.isDaily(id),
               (DailyLoopRuntime.record?.settings.mode != .reminders ||
                !DailyReminders.matchesLegacyOwner(id, owner: AuthService.shared.accountKey)) { return [] }
            if let attribution {
                if remote { DailyLoopRuntime.observeCampaign(attribution, deliveredAt: deliveredAt) }
                Telemetry.shared.notification(attribution, kind: .received, owner: AuthService.shared.accountKey)
            }
            return [.banner, .sound, .list]
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let remote = response.notification.request.trigger is UNPushNotificationTrigger
        let request = response.notification.request
        if !remote, request.identifier.hasPrefix(DailyLoopReceipt.prefix) {
            let id = request.identifier
            let date = response.notification.date
            if let receipt = DailyLoopReceipt.decode(request.content.userInfo, id: id) {
                await MainActor.run { DailyLoopRuntime.open(receipt, id: id, deliveredAt: date) }
            }
            return
        }
        let payload = PushPayload(userInfo: response.notification.request.content.userInfo,
                                  requestIdentifier: response.notification.request.identifier)
        let attribution = NotificationAttribution(userInfo: response.notification.request.content.userInfo,
            requestIdentifier: response.notification.request.identifier, remote: remote)
        let id = request.identifier
        let deliveredAt = response.notification.date
        await MainActor.run {
            guard !remote || (AuthService.shared.isSignedIn && !Self.lifecycle.requiresRevocation) else { return }
            if !remote, DailyReminders.isDaily(id),
               (DailyLoopRuntime.record?.settings.mode != .reminders ||
                !DailyReminders.matchesLegacyOwner(id, owner: AuthService.shared.accountKey)) { return }
            AppRouter.shared.open(payload.destination)
            if let attribution, ProfileStore.shared.profile != nil {
                if remote { DailyLoopRuntime.observeCampaign(attribution, deliveredAt: deliveredAt) }
                Telemetry.shared.notification(attribution, kind: .opened, owner: AuthService.shared.accountKey)
            }
        }
    }
}
