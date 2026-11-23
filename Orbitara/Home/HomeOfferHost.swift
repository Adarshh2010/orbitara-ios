import RevenueCat
import SwiftUI
import UIKit
import UserNotifications

struct HomeOfferHost: View {
    let profile: UserProfile
    let sign: String
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var offer: OfferKind?
    @State private var shown: OfferKind?
    @State private var pendingAction: OfferKind?
    @State private var destination: OfferKind?
    @State private var shownOwner = ""

    private var visitKey: String { "\(AuthService.shared.accountKey):\(router.tab == .home):\(scenePhase == .active):\(visible)" }

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onAppear { visible = true }
            .onDisappear { visible = false; offer = nil; destination = nil; pendingAction = nil }
            .task(id: visitKey) {
                guard visible, router.tab == .home, scenePhase == .active else { return }
                let uid = AuthService.shared.accountKey
                let known = await AccountPresentation.shared.refresh()
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                guard !Task.isCancelled, uid == AuthService.shared.accountKey else { return }
                var blocked: [OfferKind] = []
                if !known { blocked += [.pro, .packs, .birthChart, .compatibility] }
                if !RemoteConfigStore.shared.isEnabled("compatibility") { blocked.append(.compatibility) }
                let holdings = OfferHoldings(notificationsOn: DailyLoopRuntime.record?.settings.mode != .reminders ||
                    [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus),
                    isPro: AccountPresentation.shared.isPremium, hasBirthChart: AccountPresentation.shared.natalChartUnlocked,
                    hasCompatibilityReport: (AccountPresentation.shared.compatibilityReportsGranted ?? 0) > 0, blocked: blocked)
                guard let due = InvitationStore.shared.beginVisit(holdings: holdings) else { return }
                do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
                guard !Task.isCancelled, visible, router.tab == .home, scenePhase == .active,
                      uid == AuthService.shared.accountKey, !PurchaseService.shared.checkoutInProgress,
                      offer == nil, destination == nil, !hasPresentedController(), stillEligible(due),
                      InvitationStore.shared.markShown(due) else { return }
                shownOwner = uid; shown = due; offer = due
            }
            .sheet(item: $offer, onDismiss: leaveOffer) { kind in
                HomeOfferSheet(kind: kind, sign: sign, accept: { pendingAction = kind; offer = nil }, dismiss: { offer = nil })
            }
            .sheet(item: $destination) { kind in
                if shownOwner == AuthService.shared.accountKey {
                switch kind {
                case .pro: PaywallView()
                case .packs: QuestionStoreView()
                case .birthChart:
                    NavigationStack { PersonalReportView(profile: profile, kind: .natal).toolbar { done } }
                case .compatibility:
                    NavigationStack { CompatibilityEntry(profile: profile, mode: .match).toolbar { done } }
                case .invite:
                    NavigationStack { InviteView(profile: profile, hostTab: .home).toolbar { done } }
                case .notifications: EmptyView()
                }
                }
            }
            .onChange(of: router.tab) { _, tab in if tab != .home { offer = nil; destination = nil; pendingAction = nil } }
            .onChange(of: AuthService.shared.accountKey) { offer = nil; destination = nil; pendingAction = nil }
            .onChange(of: RemoteConfigStore.shared.revision) {
                if let offer, !stillEligible(offer) { self.offer = nil; pendingAction = nil }
                if destination == .compatibility, !RemoteConfigStore.shared.isEnabled("compatibility") { destination = nil }
            }
    }

    @ToolbarContentBuilder private var done: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { destination = nil } }
    }

    private func leaveOffer() {
        if let action = pendingAction {
            pendingAction = nil; shown = nil
            guard visible, router.tab == .home, shownOwner == AuthService.shared.accountKey, stillEligible(action) else { return }
            InvitationStore.shared.accepted(action)
            if action == .notifications { Task { await enableNotifications() } }
            else { destination = action }
        } else if let shown { InvitationStore.shared.dismissed(shown); self.shown = nil }
    }

    private func stillEligible(_ kind: OfferKind) -> Bool {
        switch kind {
        case .pro, .packs: !AccountPresentation.shared.isPremium
        case .birthChart: !AccountPresentation.shared.natalChartUnlocked
        case .compatibility: RemoteConfigStore.shared.isEnabled("compatibility") && (AccountPresentation.shared.compatibilityReportsGranted ?? 0) == 0
        case .notifications, .invite: true
        }
    }

    private func hasPresentedController() -> Bool {
        func presented(_ controller: UIViewController) -> Bool {
            controller.presentedViewController != nil || controller.isBeingPresented || controller.isBeingDismissed || controller.children.contains(where: presented)
        }
        return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .filter(\.isKeyWindow).compactMap(\.rootViewController).contains(where: presented)
    }

    private func enableNotifications() async {
        guard DailyLoopRuntime.record?.settings.mode == .reminders else { return }
        let uid = AuthService.shared.accountKey
        let center = UNUserNotificationCenter.current()
        let state = await center.notificationSettings().authorizationStatus
        guard uid == AuthService.shared.accountKey else { return }
        if state == .denied {
            if let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
            return
        }
        var granted = state == .authorized || state == .provisional || state == .ephemeral
        if state == .notDetermined { granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false }
        guard granted, uid == AuthService.shared.accountKey, DailyLoopRuntime.record?.settings.mode == .reminders else { return }
        if let morning = DailyReminders.slots.first { DailyReminders.set(morning, on: true) }
        await DailyReminders.reschedule(profile: ProfileStore.shared.profile)
    }
}

private struct HomeOfferSheet: View {
    let kind: OfferKind
    let sign: String
    let accept: () -> Void
    let dismiss: () -> Void
    private var look: (String, String, String, SkyPlate) {
        switch kind {
        case .notifications: ("Notifications", "Your reading, every morning", "Turn on notifications", .cancer)
        case .pro: ("Orbitara Pro", ProBenefits.questionAllowance, "See Pro", .orion)
        case .packs: ("Question packs", "Ask more today, no waiting", "See question packs", .cassiopeia)
        case .birthChart: ("Your birth chart", "Your chart, written for you", "See your chart report", SkyPlate.forSign(sign) ?? .pegasus)
        case .compatibility: ("Compatibility", "How well do you two fit?", "Check a match", .gemini)
        case .invite: ("Invite a friend", "Give a friend 5 free questions, and get 5 too", "Invite a friend", .cygnus)
        }
    }
    private var price: String? {
        let store = PurchaseService.shared
        switch kind {
        case .notifications: return "Change it any time in Profile"
        case .invite: return nil
        case .pro: return store.packages.first { $0.packageType == .annual }.map { "From \($0.storeProduct.localizedPriceString) a year" }
        case .packs: return QuestionPack.allCases.first.flatMap { store.questionPackages[$0.rawValue] }.map { "From \($0.storeProduct.localizedPriceString)" }
        case .birthChart: return store.productPackages[OneTimeProduct.natalChart.rawValue].map { "\($0.storeProduct.localizedPriceString), yours to keep" }
        case .compatibility: return store.productPackages[OneTimeProduct.compatibilityReport.rawValue].map { "\($0.storeProduct.localizedPriceString) a report" }
        }
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                EngravedSky(plate: look.3, placement: .vignette, intensity: 1.1, grain: false).frame(height: 190).clipped()
                Eyebrow(look.0)
                Text(look.1).textStyle(.ritual.size(30, lineHeight: 36)).multilineTextAlignment(.center)
                if let price { Text(price).textStyle(.todayCaption).foregroundStyle(.inkMuted).multilineTextAlignment(.center) }
                PrimaryPill(look.2, action: accept).padding(.top, 8)
                Button("Not now", action: dismiss).frame(minHeight: 48)
            }.padding(24)
        }
        .foregroundStyle(.ink).background(Color.canvas).tint(.gold)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        .task { if kind != .notifications && kind != .invite { await PurchaseService.shared.loadPackages() } }
    }
}
