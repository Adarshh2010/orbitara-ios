import SwiftUI
import UIKit

/// The five tabs (Android: ui/main/MainScreen.kt, MainDestination.kt and BottomNavBar.kt), under
/// Orbitara's own tab bar, the same bar on both phones.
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
    @State private var fullPageTabs: Set<Destination> = []

    private var showsDock: Bool { !keyboardUp && !fullPageTabs.contains(router.tab) }

    var body: some View {
        ZStack {
            ForEach(Destination.allCases, id: \.self) { tab in
                if visited.contains(tab) || tab == router.tab {
                    page(tab)
                        .onPreferenceChange(FullPageNavigationKey.self) { presented in
                            guard fullPageTabs.contains(tab) != presented else { return }
                            if presented { fullPageTabs.insert(tab) }
                            else { fullPageTabs.remove(tab) }
                        }
                        .opacity(tab == router.tab ? 1 : 0)
                        .allowsHitTesting(tab == router.tab)
                        .accessibilityHidden(tab != router.tab)
                }
            }
        }
        .animation(OrbitaraMotion.animation(.quick, reduced: reduceMotion), value: router.tab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsDock {
                OrbitaraDock(selection: Binding(get: { router.tab }, set: { router.tab = $0 }))
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(OrbitaraMotion.animation(.quick, reduced: reduceMotion), value: showsDock)
        .onChange(of: router.tab, initial: true) { _, tab in
            visited.insert(tab)
            if let screen = TelemetryScreen(rawValue: tab.title.lowercased()) { Telemetry.shared.screen(screen) }
        }
        .task(id: ChartProfileKey(profile: profile)) {
            _ = await ChartSnapshotBridge.prepare(ChartBirthInput(profile))
        }
        .sheet(isPresented: Binding(get: { router.proRequested && !AccountPresentation.shared.isPremium },
                                    set: { if !$0 { router.proRequested = false } })) {
            PaywallView(reason: .general)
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

/// Orbitara's tab bar (Android: BottomNavBar, drawn the same): a quiet, full-width bar resting
/// on the page, not a floating capsule. The page's own paper under a fine hairline, five fixed
/// places each with its icon and name, so the thumb learns where everything lives. The open tab is
/// in full ink with a filled icon, and a slim gold ribbon on the hairline above it glides to the
/// next tab with a soft spring.
struct OrbitaraDock: View {
    @Binding var selection: MainTabView.Destination

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let ribbonWidth: CGFloat = 22

    /// Taller when system text is larger, as on Android; normal sizes keep their rhythm.
    private var barHeight: CGFloat {
        typeSize >= .accessibility1 ? 64 : typeSize >= .xxLarge ? 66 : 58
    }
    private var iconOnlyLabels: Bool { typeSize >= .accessibility1 }

    var body: some View {
        let tabs = MainTabView.Destination.allCases
        let index = CGFloat(tabs.firstIndex(of: selection) ?? 0)
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(tabs.count)
            ZStack(alignment: .topLeading) {
                // The ribbon: a short gold mark on the hairline above the open tab. Only it moves.
                UnevenRoundedRectangle(bottomLeadingRadius: 2, bottomTrailingRadius: 2)
                    .fill(Color.gold)
                    .frame(width: Self.ribbonWidth, height: 2)
                    .offset(x: slot * index + (slot - Self.ribbonWidth) / 2)
                    .animation(reduceMotion ? nil : .interpolatingSpring(stiffness: 480, damping: 44), value: selection)
                HStack(spacing: 0) {
                    ForEach(tabs, id: \.self) { tab in item(tab) }
                }
            }
        }
        .frame(height: barHeight)
        .padding(.horizontal, 8)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background {
            Color.canvas
                .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 0.6) }
                .ignoresSafeArea(edges: .bottom)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func item(_ tab: MainTabView.Destination) -> some View {
        let selected = tab == selection
        return Button {
            guard !selected else { return }
            selection = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.symbol)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: iconOnlyLabels ? 25 : 21, weight: selected ? .medium : .light))
                    .frame(height: iconOnlyLabels ? 30 : 24)
                if !iconOnlyLabels {
                    Text(tab.title)
                        .font(OrbitaraFont.sans(11, selected ? .semibold : .medium))
                        .tracking(0.1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(selected ? Color.ink : Color.inkMuted)
            .animation(OrbitaraMotion.animation(.quick, reduced: reduceMotion), value: selected)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraTabPress)
        .accessibilityLabel(tab.title)
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.symbol).labelStyle(.titleAndIcon)
        }
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

/// Navigation bar titles in the serif. The tab bar is the app's own OrbitaraDock, so no
/// UITabBar or UITabBarItem appearance is set: each appearance setter installs runtime swizzles
/// at launch, and on a memory-starved machine those three unused ones held the first frame
/// back for many seconds (a dark screen).
enum TabBarStyle {
    static func apply() {
        // Native navigation bars (large titles that shrink on scroll, swipe back), set in
        // Orbitara's serif and ink. Backgrounds stay the system's own.
        let ink = UIColor(named: "Ink") ?? .label
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: OrbitaraFont.uiFont(.serif, .regular, size: 36), .foregroundColor: ink]
        bar.titleTextAttributes = [.font: OrbitaraFont.uiFont(.sans, .semibold, size: 17), .foregroundColor: ink]
    }
}
