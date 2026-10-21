import SwiftUI
import UIKit

/// The five tabs (Android: ui/main/MainScreen.kt, MainDestination.kt and BottomNavBar.kt).
///
/// The tabs keep their state as a native TabView does; the bar itself is Orbitara's floating dock,
/// drawn the same on both phones: a capsule over glass with a hairline rim, a short gold rule
/// that glides to the chosen tab, and the chosen icon filled in gold.
struct MainTabView: View {
    let profile: UserProfile

    enum Destination: Hashable, CaseIterable {
        case home, ask, journal, explore, profile

        var title: String {
            switch self {
            case .home: "Home"
            case .ask: "Ask"
            case .journal: "Journal"
            case .explore: "Explore"
            case .profile: "Profile"
            }
        }

        var symbol: String {
            switch self {
            case .home: "house"
            case .ask: "bubble.left.and.text.bubble.right"
            case .journal: "book.closed"
            case .explore: "sparkles"
            case .profile: "person.crop.circle"
            }
        }
    }

    @Environment(AppRouter.self) private var router
    @State private var keyboardUp = false

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            HomeView(profile: profile)
                .toolbar(.hidden, for: .tabBar)
                .tag(Destination.home)
            AskView(profile: profile)
                .toolbar(.hidden, for: .tabBar)
                .tag(Destination.ask)
            JournalView()
                .toolbar(.hidden, for: .tabBar)
                .tag(Destination.journal)
            ExploreView(profile: profile)
                .toolbar(.hidden, for: .tabBar)
                .tag(Destination.explore)
            ProfileView(profile: profile)
                .toolbar(.hidden, for: .tabBar)
                .tag(Destination.profile)
        }
        .tint(.gold)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !keyboardUp {
                OrbitaraDock(selection: $router.tab)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: keyboardUp)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }
}

/// Orbitara's floating dock (Android: BottomNavBar), the same size, colours and motion on both
/// phones, over iOS's own glass.
struct OrbitaraDock: View {
    @Binding var selection: MainTabView.Destination

    @Namespace private var rule
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        HStack(spacing: 0) {
            ForEach(MainTabView.Destination.allCases, id: \.self) { tab in
                let selected = tab == selection
                Button {
                    guard !selected else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { selection = tab }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.symbol)
                            .symbolVariant(selected ? .fill : .none)
                            .font(.system(size: 20, weight: selected ? .semibold : .regular))
                            .frame(height: 26)
                            .symbolEffect(.bounce, value: selected)
                        Text(tab.title)
                            .font(OrbitaraFont.sans(10, selected ? .semibold : .regular))
                            .tracking(0.2)
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? Color.gold : Color.inkMuted)
                    .scaleEffect(selected ? 1.06 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .top) {
                        if selected {
                            Capsule()
                                .fill(Color.gold)
                                .frame(width: 26, height: 2)
                                .matchedGeometryEffect(id: "rule", in: rule)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(DockPressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .frame(height: 64)
        .background {
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(Capsule().fill(dark ? Color(red: 0.063, green: 0.063, blue: 0.082).opacity(0.86) : Color(red: 0.98, green: 0.969, blue: 0.941).opacity(0.9)))
        }
        .overlay(Capsule().strokeBorder(dark ? Color.white.opacity(0.14) : Color(red: 0.827, green: 0.788, blue: 0.714), lineWidth: 0.8))
        .clipShape(Capsule())
        .shadow(color: .black.opacity(dark ? 0.45 : 0.12), radius: 18, y: 8)
        .frame(maxWidth: 640)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A light press: the tab sinks a little under the finger, as on Android.
private struct DockPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// Tab labels in DM Sans, unselected items in the muted ink, as on Android; navigation bar
/// titles in the serif.
enum TabBarStyle {
    static func apply() {
        let font = OrbitaraFont.uiFont(.sans, .medium, size: 10)
        let item = UITabBarItem.appearance()
        item.setTitleTextAttributes([.font: font], for: .normal)
        item.setTitleTextAttributes([.font: font], for: .selected)
        UITabBar.appearance().unselectedItemTintColor = UIColor(named: "InkMuted")

        // Native navigation bars (large titles that shrink on scroll, swipe back), set in
        // Orbitara's serif and ink. Backgrounds stay the system's own.
        let ink = UIColor(named: "Ink") ?? .label
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: OrbitaraFont.uiFont(.serif, .regular, size: 36), .foregroundColor: ink]
        bar.titleTextAttributes = [.font: OrbitaraFont.uiFont(.sans, .semibold, size: 17), .foregroundColor: ink]
    }
}
