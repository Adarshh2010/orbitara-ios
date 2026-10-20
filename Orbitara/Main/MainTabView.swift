import SwiftUI
import UIKit

/// The five tabs (Android: ui/main/MainScreen.kt and MainDestination.kt), as a native tab bar.
///
/// Android draws its own floating pill with a gold selection; the iOS tab bar already floats, so
/// this keeps the system bar and gives it the same gold selection and muted rest state.
struct MainTabView: View {
    let profile: UserProfile

    enum Destination: Hashable {
        case home, ask, journal, explore, profile
    }

    @SceneStorage("orbitara.selectedTab") private var selectedName = "home"

    private var selection: Binding<Destination> {
        Binding(
            get: { Destination(name: selectedName) },
            set: { selectedName = $0.name }
        )
    }

    var body: some View {
        TabView(selection: selection) {
            HomeView(profile: profile)
                .tabItem { Label("Home", systemImage: "house") }
                .tag(Destination.home)
            AskView(profile: profile)
                .tabItem { Label("Ask", systemImage: "bubble.left") }
                .tag(Destination.ask)
            JournalView()
                .tabItem { Label("Journal", systemImage: "book") }
                .tag(Destination.journal)
            ExploreView(profile: profile)
                .tabItem { Label("Explore", systemImage: "magnifyingglass") }
                .tag(Destination.explore)
            ProfileView(profile: profile)
                .tabItem { Label("Profile", systemImage: "person") }
                .tag(Destination.profile)
        }
        .tint(.gold)
    }
}

private extension MainTabView.Destination {
    init(name: String) {
        switch name {
        case "ask": self = .ask
        case "journal": self = .journal
        case "explore": self = .explore
        case "profile": self = .profile
        default: self = .home
        }
    }

    var name: String {
        switch self {
        case .home: "home"
        case .ask: "ask"
        case .journal: "journal"
        case .explore: "explore"
        case .profile: "profile"
        }
    }
}

/// Tab labels in DM Sans, unselected items in the muted ink, as on Android.
enum TabBarStyle {
    static func apply() {
        let font = OrbitaraFont.uiFont(.sans, .medium, size: 10)
        let item = UITabBarItem.appearance()
        item.setTitleTextAttributes([.font: font], for: .normal)
        item.setTitleTextAttributes([.font: font], for: .selected)
        UITabBar.appearance().unselectedItemTintColor = UIColor(named: "InkMuted")
    }
}
