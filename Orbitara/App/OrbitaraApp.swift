import FirebaseCore
import GoogleSignIn
import SwiftUI

@main
struct OrbitaraApp: App {
    @State private var appearance: Appearance
    @State private var profiles: ProfileStore
    @State private var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(PushService.self) private var push

    init() {
        // The same Firebase project as Android (GoogleService-Info.plist), before anything reads Auth.
        AppCheckSetup.install()
        FirebaseApp.configure()
        _appearance = State(initialValue: Appearance.shared)
        _profiles = State(initialValue: ProfileStore.shared)
        _router = State(initialValue: AppRouter.shared)
        let existingInstallation = UserDefaults.standard.dictionaryRepresentation().keys.contains { $0.hasPrefix("orbitara.") }
        let freshInstall = AuthService.shared.user == nil && ProfileStore.shared.profile == nil && !existingInstallation
        Telemetry.shared.firstOpen(freshInstall: freshInstall)
        BackendClient.measure = Telemetry.backend
        PurchaseService.shared.configure()
        TabBarStyle.apply()
        _ = EngagementStore.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .environment(profiles)
                .environment(router)
                .preferredColorScheme(appearance.colorScheme)
                .task(id: "\(AuthService.shared.accountKey):\(AuthService.shared.isSignedIn)") {
                    ReferralStore.shared.reset()
                    await ReferralStore.shared.resumePending()
                }
                .task(id: "\(AuthService.shared.accountKey):\(scenePhase == .active)") {
                    RemoteConfigStore.shared.reset(for: AuthService.shared.accountKey)
                    guard scenePhase == .active else { return }
                    while !Task.isCancelled {
                        await RemoteConfigStore.shared.refresh()
                        do { try await Task.sleep(for: .seconds(1800)) } catch { return }
                    }
                }
                .task(id: AuthService.shared.accountKey) {
                    Telemetry.shared.reset()
                    // Purchases follow the Firebase account, as Android's BillingManager does.
                    let key = AuthService.shared.accountKey
                    PalmSessionStore.pruneExpired()
                    AccountState.shared.reset(for: key)
                    AskedMemory.shared.activate(key)
                    ReadingRecordStore.shared.reset(for: key)
                    if key != "local" { await PurchaseService.shared.bind(uid: key) }
                    // Plans and the coupons the store offers this account load with it, as on
                    // Android, so Today, Ask and Profile can name a coupon before Pro is opened.
                    if AuthService.shared.isSignedIn, key == AuthService.shared.accountKey { await PurchaseService.shared.loadPackages() }
                }
                .task(id: scenePhase == .active && profiles.profile != nil ? profiles.lease : nil) {
                    guard scenePhase == .active, profiles.profile != nil else { return }
                    await StreakStore.shared.checkRestore()
                }
                .task(id: "push:\(AuthService.shared.accountKey):\(AuthService.shared.isSignedIn):\(scenePhase == .active)") {
                    guard scenePhase == .active, AuthService.shared.isSignedIn else {
                        PushService.cancelRegistration()
                        return
                    }
                    await PushService.synchronize()
                }
                .task(id: scenePhase == .active ? DailyLoopRuntime.session : nil) {
                    guard scenePhase == .active, DailyLoopRuntime.session != nil else { return }
                    await DailyLoopRuntime.activate()
                }
                .task(id: "journal:\(AuthService.shared.accountKey):\(AuthService.shared.isSignedIn):\(scenePhase == .active)") {
                    guard scenePhase == .active, AuthService.shared.isSignedIn else {
                        JournalCloudBridge.shared.cancel()
                        return
                    }
                    JournalCloudBridge.shared.request(owner: AuthService.shared.accountKey)
                }
                .task(id: "library:\(scenePhase == .active)") {
                    guard scenePhase == .active else { PublishedLibraryStore.shared.cancel(); return }
                    await PublishedLibraryStore.shared.refresh()
                }
                .task {
                    Telemetry.shared.active(scenePhase == .active)
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(30)) } catch { return }
                        if scenePhase == .active { await Telemetry.shared.flush() }
                    }
                }
                .task(id: SkyLiveRefreshKey(owner: AuthService.shared.accountKey, input: SkyLiveBridge.input, foreground: scenePhase == .active)) {
                    SkyLiveBridge.shared.sync()
                    guard scenePhase == .active else { return }
                    while !Task.isCancelled {
                        await SkyLiveBridge.shared.reconcile()
                        do { try await Task.sleep(for: .seconds(300)) } catch { return }
                    }
                }
                .onOpenURL { url in
                    if url.scheme?.lowercased() == "orbitara" {
                        if router.open(url) { Task { await SkyLiveBridge.shared.reconcile() } }
                    } else {
                        GIDSignIn.sharedInstance.handle(url)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    if scenePhase == .active, profiles.profile != nil { StreakStore.shared.checkIn() }
                    Task { await SkyLiveBridge.shared.reconcile() }
                    Task { await DailyReminders.reschedule(profile: profiles.profile) }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active || phase == .background { Telemetry.shared.active(phase == .active) }
            if phase == .background { Task { await Telemetry.shared.flush() } }
            if phase == .background { InvitationStore.shared.backgrounded() }
            if phase == .active {
                PalmSessionStore.pruneExpired()
                appearance.refresh()
                if profiles.profile != nil { StreakStore.shared.checkIn() }
            }
        }
    }
}
