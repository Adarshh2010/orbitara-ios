import FirebaseCore
import GoogleSignIn
import SwiftUI

@main
struct OrbitaraApp: App {
    @State private var appearance = Appearance.shared
    @State private var profiles = ProfileStore.shared
    @State private var router = AppRouter.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // The same Firebase project as Android (GoogleService-Info.plist), before anything reads Auth.
        FirebaseApp.configure()
        PurchaseService.shared.configure()
        TabBarStyle.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .environment(profiles)
                .environment(router)
                .preferredColorScheme(appearance.colorScheme)
                .task(id: AuthService.shared.accountKey) {
                    // Purchases follow the Firebase account, as Android's BillingManager does.
                    let key = AuthService.shared.accountKey
                    if key != "local" { await PurchaseService.shared.bind(uid: key) }
                }
                .onOpenURL { url in
                    // Widgets open the app on today's page; everything else is Google's sign-in.
                    if url.scheme == "orbitara" {
                        router.tab = .home
                    } else {
                        GIDSignIn.sharedInstance.handle(url)
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { appearance.refresh() }
        }
    }
}
