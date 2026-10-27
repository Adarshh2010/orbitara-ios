import SwiftUI

/// Only an explicit tap hands text to iOS. Fatigue is recorded when the composer appears.
struct ReadingTextShareButton: View {
    let text: String
    let title: String
    var iconOnly = false
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var owner = AuthService.shared.accountKey
    @State private var tab: MainTabView.Destination?
    @State private var delivery: StudioDelivery?

    private var active: Bool { owner == AuthService.shared.accountKey && tab == router.tab && scenePhase == .active }
    var body: some View {
        Button {
            guard active, !text.isEmpty else { return }
            delivery = StudioDelivery(destination: .share([text]))
        } label: {
            if iconOnly { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
            else { Label(title, systemImage: "square.and.arrow.up").frame(minHeight: 44) }
        }.accessibilityLabel(title)
        .onAppear { tab = router.tab }
        .sheet(item: $delivery) { item in
            StudioDeliveryController(delivery: item, stillValid: { active },
                openedShare: { if active { InvitationStore.shared.shareComposerOpened() } }, finished: { _ in delivery = nil })
        }
        .onChange(of: AuthService.shared.accountKey) { delivery = nil }
        .onChange(of: router.tab) { if tab != router.tab { delivery = nil } }
        .onChange(of: text) { delivery = nil }
        .onDisappear { delivery = nil }
    }
}
