import SwiftUI

struct ShareCardButton: View {
    let input: ShareCardInput
    let title: String
    var iconOnly = false
    /// A plain word, as in Ask's answer footer (Android ActionWord).
    var asWord = false
    var wordColor = Color.inkSecondary
    var explanation: String?
    @Environment(AppRouter.self) private var router
    @State private var owner = AuthService.shared.accountKey
    @State private var hostTab: MainTabView.Destination?
    @State private var presented = false

    var body: some View {
        Button { if owner == AuthService.shared.accountKey, hostTab == router.tab { presented = true } } label: {
            if let explanation {
                TodayCard(padding: 14) {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(title).textStyle(.ritual.size(19, lineHeight: 24)).foregroundStyle(.ink)
                            Text(explanation).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            Text("Make a card").textStyle(.todayCaption.weight(.semibold)).foregroundStyle(.gold)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "square.and.arrow.up").foregroundStyle(.gold)
                    }.frame(minHeight: 48)
                }
            } else if asWord {
                Text(title).font(OrbitaraFont.sans(15, .medium)).foregroundStyle(wordColor).frame(minHeight: 48)
            } else if iconOnly { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
            else { Label(title, systemImage: "square.and.arrow.up").frame(minHeight: 44) }
        }.buttonStyle(.plain).accessibilityLabel(asWord ? "Share as a card" : title).accessibilityHint(explanation ?? "Preview and edit an image before sharing")
        .onAppear { hostTab = router.tab }
        .sheet(isPresented: $presented) {
            if owner == AuthService.shared.accountKey { NavigationStack { ShareImageStudio(input: input) } }
        }
        .onChange(of: input) { presented = false }
        .onChange(of: AuthService.shared.accountKey) { presented = false }
        .onChange(of: router.tab) { if hostTab != router.tab { presented = false } }
    }
}
