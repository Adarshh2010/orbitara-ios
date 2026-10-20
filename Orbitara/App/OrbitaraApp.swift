import SwiftUI

@main
struct OrbitaraApp: App {
    @State private var appearance = Appearance.shared
    @State private var profiles = ProfileStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        TabBarStyle.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .environment(profiles)
                .preferredColorScheme(appearance.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { appearance.refresh() }
        }
    }
}
