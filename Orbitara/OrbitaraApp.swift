import SwiftUI

@main
struct OrbitaraApp: App {
    @State private var appearance = Appearance.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .preferredColorScheme(appearance.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { appearance.refresh() }
        }
    }
}
