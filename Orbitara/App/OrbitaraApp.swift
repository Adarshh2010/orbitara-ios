import FirebaseCore
import GoogleSignIn
import SwiftUI

@main
struct OrbitaraApp: App {
    @State private var appearance = Appearance.shared
    @State private var profiles = ProfileStore.shared
    @State private var router = AppRouter()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // The same Firebase project as Android (GoogleService-Info.plist), before anything reads Auth.
        FirebaseApp.configure()
        TabBarStyle.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .environment(profiles)
                .environment(router)
                .preferredColorScheme(appearance.colorScheme)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { appearance.refresh() }
        }
    }
}
