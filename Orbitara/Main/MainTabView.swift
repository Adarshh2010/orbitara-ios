import SwiftUI
import UIKit

/// The five tabs (Android: ui/main/MainScreen.kt, MainDestination.kt and BottomNavBar.kt), under
/// Orbitara's own floating dock, the same bar on both phones.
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
            case .ask: "bubble.left"
            case .journal: "book.closed"
            case .explore: "safari"
            case .profile: "person"
            }
        }
    }

    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var keyboardUp = false
    /// Tabs opened so far: each is built on its first visit and then kept, so scroll positions,
    /// drafts and pushed pages survive switching tabs, as with a native tab bar.
    @State private var visited: Set<Destination> = []

    var body: some View {
        ZStack {
            ForEach(Destination.allCases, id: \.self) { tab in
                if visited.contains(tab) || tab == router.tab {
                    page(tab)
                        .opacity(tab == router.tab ? 1 : 0)
                        .allowsHitTesting(tab == router.tab)
                        .accessibilityHidden(tab != router.tab)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: router.tab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !keyboardUp {
                OrbitaraDock(selection: Binding(get: { router.tab }, set: { router.tab = $0 }))
                    .background(alignment: .bottom) {
                        // Only within the dock's own height: nothing placed above the dock is covered.
                        LinearGradient(colors: [Color.canvas.opacity(0), Color.canvas.opacity(0.85), Color.canvas],
                                       startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: keyboardUp)
        .onChange(of: router.tab, initial: true) { _, tab in
            visited.insert(tab)
            if let screen = TelemetryScreen(rawValue: tab.title.lowercased()) { Telemetry.shared.screen(screen) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }

    @ViewBuilder
    private func page(_ tab: Destination) -> some View {
        switch tab {
        case .home: HomeView(profile: profile)
        case .ask: AskView(profile: profile)
        case .journal: JournalView().modifier(RemoteFeatureGate(key: "journal", title: "Journal"))
        case .explore: ExploreView(profile: profile)
        case .profile: ProfileView(profile: profile)
        }
    }
}

/// Orbitara's floating dock (Android: BottomNavBar, drawn the same). A glass capsule with a
/// fine metallic rim; the chosen tab becomes a small jewel, espresso by day and gold by night,
/// holding its icon and name, and glides to the next tab when another is chosen. The rest show
/// their icons alone.
struct OrbitaraDock: View {
    @Binding var selection: MainTabView.Destination

    @Namespace private var jewel
    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The palette both phones share.
    enum Palette {
        static let espresso = Color(red: 0.165, green: 0.129, blue: 0.094)
        static let champagne = Color(red: 0.95, green: 0.88, blue: 0.70)
        static let obsidian = Color(red: 0.063, green: 0.063, blue: 0.082)
        static let ivory = Color(red: 0.98, green: 0.969, blue: 0.941)
    }

    var body: some View {
        let dark = colorScheme == .dark
        ViewThatFits(in: .horizontal) {
            items(dark: dark, showsSelectedTitle: true)
            items(dark: dark, showsSelectedTitle: false)
        }
        .padding(.horizontal, 12)
        .frame(height: 64)
        .background {
            ZStack {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill((dark ? Palette.obsidian : Palette.ivory).opacity(dark ? 0.82 : 0.86))
            }
        }
        .overlay {
            // A metallic rim: gold catching the light along the top, fading into the hairline.
            Capsule()
                .strokeBorder(
                    LinearGradient(colors: [Color.gold.opacity(dark ? 0.55 : 0.45), Color.hairline.opacity(dark ? 0.35 : 0.9)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
        }
        .clipShape(Capsule())
        .shadow(color: .black.opacity(dark ? 0.55 : 0.10), radius: 24, y: 12)
        .shadow(color: .black.opacity(dark ? 0.30 : 0.06), radius: 3, y: 1)
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func items(dark: Bool, showsSelectedTitle: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(MainTabView.Destination.allCases, id: \.self) { tab in
                item(tab, dark: dark, showsSelectedTitle: showsSelectedTitle)
            }
        }
    }

    private func item(_ tab: MainTabView.Destination, dark: Bool, showsSelectedTitle: Bool) -> some View {
        let selected = tab == selection
        return Button {
            guard !selected else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.82)) { selection = tab }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: tab.symbol)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: selected ? 16 : 20, weight: selected ? .semibold : .light))
                if selected && showsSelectedTitle {
                    Text(tab.title)
                        .font(OrbitaraFont.sans(13, .semibold))
                        .tracking(0.2)
                        .fixedSize()
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .leading)))
                }
            }
            .foregroundStyle(selected ? (dark ? Palette.obsidian : Palette.champagne) : Color.inkMuted)
            .padding(.horizontal, selected && showsSelectedTitle ? 18 : 0)
            .frame(minWidth: 44, minHeight: 42)
            .background {
                if selected {
                    Capsule()
                        .fill(dark ? Color.gold : Palette.espresso)
                        .overlay(Capsule().strokeBorder(Color.gold.opacity(dark ? 0.0 : 0.6), lineWidth: 0.7))
                        .shadow(color: (dark ? Color.gold : Palette.espresso).opacity(0.35), radius: 8, y: 3)
                        .matchedGeometryEffect(id: showsSelectedTitle ? "jewel-title" : "jewel-icons", in: jewel)
                }
            }
            // The jewel keeps its full width; the other tabs share what is left.
            .fixedSize(horizontal: selected, vertical: false)
            .frame(maxWidth: selected ? nil : .infinity)
            .frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(DockPressStyle())
        .layoutPriority(selected ? 1 : 0)
        .accessibilityLabel(tab.title)
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.symbol).labelStyle(.titleAndIcon)
        }
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

/// A light press: the tab sinks a little under the finger, as on Android.
private struct DockPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.72), value: configuration.isPressed)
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
