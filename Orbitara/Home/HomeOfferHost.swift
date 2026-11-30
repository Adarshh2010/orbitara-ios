import SwiftUI
import UIKit
import UserNotifications

struct HomeOfferHost: View {
    let profile: UserProfile
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var offer: OfferKind?
    @State private var shown: OfferKind?
    @State private var pendingAction: OfferKind?
    @State private var showsInvite = false
    @State private var shownOwner = ""

    private var visitKey: String { "\(AuthService.shared.accountKey):\(router.tab == .home):\(scenePhase == .active):\(visible)" }

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onAppear { visible = true }
            .onDisappear { visible = false; clearPresentation() }
            .task(id: visitKey) {
                guard visible, router.tab == .home, scenePhase == .active else { return }
                let uid = AuthService.shared.accountKey
                _ = await AccountPresentation.shared.refresh()
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                guard !Task.isCancelled, uid == AuthService.shared.accountKey else { return }
                let holdings = OfferHoldings.homeInvitations(notificationsOn: DailyLoopRuntime.record?.settings.mode != .reminders ||
                    [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus))
                guard let due = InvitationStore.shared.beginVisit(holdings: holdings), due.isHomeInvitation else { return }
                do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
                guard !Task.isCancelled, visible, router.tab == .home, scenePhase == .active,
                      uid == AuthService.shared.accountKey, !PurchaseService.shared.checkoutInProgress,
                      offer == nil, !showsInvite, !hasPresentedController(),
                      InvitationStore.shared.markShown(due) else { return }
                shownOwner = uid; shown = due; offer = due
            }
            .sheet(item: $offer, onDismiss: leaveOffer) { kind in
                HomeOfferSheet(kind: kind, accept: { pendingAction = kind; offer = nil }, dismiss: { offer = nil })
            }
            .sheet(isPresented: $showsInvite) {
                if shownOwner == AuthService.shared.accountKey {
                    NavigationStack { InviteView(profile: profile, hostTab: .home).toolbar { done } }
                }
            }
            .onChange(of: router.tab) { _, tab in if tab != .home { clearPresentation() } }
            .onChange(of: AuthService.shared.accountKey) { clearPresentation() }
    }

    @ToolbarContentBuilder private var done: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { showsInvite = false } }
    }

    private func clearPresentation() {
        offer = nil; pendingAction = nil; showsInvite = false
    }

    private func leaveOffer() {
        if let action = pendingAction {
            pendingAction = nil; shown = nil
            guard visible, router.tab == .home, shownOwner == AuthService.shared.accountKey else { return }
            InvitationStore.shared.accepted(action)
            if action == .notifications { Task { await enableNotifications() } }
            else { showsInvite = true }
        } else if let shown { InvitationStore.shared.dismissed(shown); self.shown = nil }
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
    let accept: () -> Void
    let dismiss: () -> Void
    private var look: (String, String, String, SkyPlate) {
        kind == .notifications
            ? ("Notifications", "Your reading, every morning", "Turn on notifications", .cancer)
            : ("Invite a friend", "Give a friend 5 free questions, and get 5 too", "Invite a friend", .cygnus)
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                EngravedSky(plate: look.3, placement: .vignette, intensity: 1.1, grain: false).frame(height: 190).clipped()
                Eyebrow(look.0)
                Text(look.1).textStyle(.ritual.size(30, lineHeight: 36)).multilineTextAlignment(.center)
                if kind == .notifications {
                    Text("Change it any time in Profile").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                }
                PrimaryPill(look.2, action: accept).padding(.top, 8)
                Button("Not now", action: dismiss).frame(minHeight: 48)
            }.padding(24)
        }
        .foregroundStyle(.ink).background(Color.canvas).tint(.gold)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}
