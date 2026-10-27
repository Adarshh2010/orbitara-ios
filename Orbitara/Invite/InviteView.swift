import SwiftUI
import UIKit

struct InviteView: View {
    let profile: UserProfile
    var hostTab: MainTabView.Destination = .profile
    @Environment(AppRouter.self) private var router
    @State private var store = ReferralStore.shared
    @State private var audience: InviteAudience?
    @State private var typedCode = ""
    @State private var showsLogin = false
    @State private var share: InviteShareItem?
    @State private var exportError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let incoming = store.incomingCode {
                    TodayCard {
                        Eyebrow("A friend's invite")
                        Text("An invitation to ask your chart").textStyle(.heroHeadline.size(28, lineHeight: 34)).padding(.top, 8)
                        Text("Invite code: \(incoming)").textStyle(.todayBody).padding(.top, 8)
                        if !AuthService.shared.isSignedIn {
                            PrimaryPill("Log in to use this invite") { showsLogin = true }.padding(.top, 16)
                        }
                    }
                }
                if store.isWorking { ProgressView("Checking your invite…").tint(.gold) }
                if store.isForCurrentAccount, let message = store.message { Text(message).textStyle(.todayBody).accessibilityAddTraits(.updatesFrequently) }
                if AuthService.shared.isSignedIn, let balance = AccountState.shared.questionsAvailable {
                    Text(balance == 1 ? "1 question available" : "\(balance) questions available")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                if let audience {
                    InviteCard(audience: audience, sign: SunSign.name(month: profile.birthMonth, day: profile.birthDay), inviteCode: store.code)
                        .frame(width: 360, height: 640).scaleEffect(0.7).frame(width: 252, height: 448)
                        .frame(maxWidth: .infinity).accessibilityHidden(true)
                    Button("Choose someone else") { self.audience = nil }.frame(minHeight: 44)
                } else {
                    Eyebrow("Share Orbitara")
                    Text("Who should ask the sky with you?").textStyle(.ritual.size(28, lineHeight: 34))
                    Text("You both get 5 free questions").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    ForEach(InviteAudience.allCases) { item in
                        Button { audience = item } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.title).textStyle(.ritual.size(22, lineHeight: 26))
                                    Text(item.detail).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                                }
                                Spacer()
                                Text("Make it").textStyle(.todayCaption).foregroundStyle(.gold)
                            }.frame(minHeight: 64)
                        }.buttonStyle(.plain)
                        Hairline()
                    }
                }

                if AuthService.shared.isSignedIn {
                    if let code = store.code, store.owner == AuthService.shared.accountKey {
                        LabeledContent("Your invite code") { Text(code).font(.system(.body, design: .monospaced)).textSelection(.enabled) }
                        if audience != nil { PrimaryPill("Share invite", action: prepareShare) }
                    } else if !store.isWorking {
                        Button("Prepare my invite") { Task { await store.loadCode() } }.frame(minHeight: 44)
                    }
                    if let joined = AccountState.shared.referralBonusesPaid {
                        Text(joined == 1 ? "1 friend joined with your invite" : "\(joined) friends joined with your invite")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                } else if store.incomingCode == nil {
                    PrimaryPill("Log in to invite a friend") { showsLogin = true }
                }
                Text("Your friend can enter your code after creating an account. They get 5 questions when the invite is accepted; you get 5 after their first answered question. Invites apply to new accounts within 30 days, up to 25 rewarded invites per referrer. Rewards are confirmed by Orbitara.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Hairline()
                Eyebrow("Have an invite?")
                TextField("Enter a friend's code", text: $typedCode)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder).accessibilityLabel("Friend's invite code")
                Button("Apply invite") {
                    if AuthService.shared.isSignedIn { Task { await store.apply(typedCode) } }
                    else if store.capture(typedCode) { showsLogin = true }
                }.disabled(store.isWorking || typedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).frame(minHeight: 44)
                if let pending = store.pendingCode, store.owner == AuthService.shared.accountKey {
                    Text("Waiting to check: \(pending)").textStyle(.todayCaption)
                    Button("Check this invite again") { Task { await store.resumePending() } }.disabled(store.isWorking).frame(minHeight: 44)
                }
                if let exportError { Text(exportError).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
            }.padding(24)
        }
        .foregroundStyle(.ink).background(Color.canvas).tint(.gold)
        .navigationTitle("Invite a friend").navigationBarTitleDisplayMode(.inline)
        .task(id: "\(AuthService.shared.accountKey):\(AuthService.shared.isSignedIn):\(router.tab == hostTab)") {
            guard router.tab == hostTab else { return }
            store.reset()
            share = nil
            await store.resumePending()
            await store.loadCode()
            await AccountState.shared.refresh()
        }
        .sheet(item: $share) { item in
            if item.owner == AuthService.shared.accountKey {
                InviteActivity(items: [item.image, item.text]) { share = nil }
                    .onAppear { InvitationStore.shared.shareComposerOpened() }
            }
        }
        .fullScreenCover(isPresented: $showsLogin) {
            AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false }, onNeedsProfile: {
                showsLogin = false; ProfileStore.shared.clear(); OnboardingDraft.clear()
            })
        }
        .onChange(of: AuthService.shared.accountKey) { share = nil; typedCode = ""; audience = nil; showsLogin = false }
        .onChange(of: router.tab) { _, tab in if tab != hostTab { share = nil; showsLogin = false } }
        .onDisappear { share = nil }
    }

    private func prepareShare() {
        guard let audience, let code = store.code, store.owner == AuthService.shared.accountKey,
              AuthService.shared.isSignedIn else { return }
        exportError = nil
        let renderer = ImageRenderer(content: InviteCard(audience: audience,
            sign: SunSign.name(month: profile.birthMonth, day: profile.birthDay), inviteCode: code).frame(width: 360, height: 640)
            .environment(\.colorScheme, .dark))
        renderer.scale = 3
        guard let image = renderer.uiImage else { exportError = "That card couldn't be prepared. Please try again."; return }
        let text = InvitePayload.text(audience: audience, code: code)
        share = InviteShareItem(owner: AuthService.shared.accountKey, image: image, text: text)
    }
}

struct InviteCard: View {
    let audience: InviteAudience
    let sign: String
    var inviteCode: String?
    private var partner: Bool { audience == .partner }
    var body: some View {
        ZStack {
            Color.canvas
            EngravedSky(plate: partner ? .gemini : (SkyPlate.forSign(sign) ?? .cygnus), placement: .feature, intensity: 0.95, grain: false, staticContent: true)
                .frame(height: 310).offset(y: -75)
            VStack(spacing: 0) {
                Text("ORBITARA").font(Font(OrbitaraFont.uiFont(.wordmark, .regular, size: 17))).tracking(5).foregroundStyle(.gold)
                Text(partner ? "YOU + ME" : "AN INVITATION").font(Font(OrbitaraFont.uiFont(.sans, .medium, size: 9))).tracking(2).padding(.top, 12)
                Spacer()
                Text(partner ? "Two charts.\nOne conversation." : "Ask the sky\nanything.")
                    .font(Font(OrbitaraFont.uiFont(.serif, .light, size: 38))).lineSpacing(4).multilineTextAlignment(.center)
                Text(partner ? "Let's see how we fit.\nCompare our charts with me." : "Love, work, your ex, what's next.\nAsk your own chart, with me.")
                    .font(Font(OrbitaraFont.uiFont(.sans, .regular, size: 12))).lineSpacing(5).multilineTextAlignment(.center)
                    .foregroundStyle(.inkSecondary).padding(.top, 18)
                Hairline().padding(.top, 32)
                Text(partner ? "Compare your charts free" : "Ask your chart free")
                    .font(Font(OrbitaraFont.uiFont(.sans, .medium, size: 11))).foregroundStyle(.gold).padding(.top, 18)
                if let inviteCode {
                    Text("Invite code: \(inviteCode)").font(.system(size: 12, weight: .medium, design: .monospaced)).padding(.top, 10)
                    Text("Profile → Invite a friend").font(Font(OrbitaraFont.uiFont(.sans, .regular, size: 9))).foregroundStyle(.inkSecondary).padding(.top, 4)
                }
            }.padding(32)
        }
        .foregroundStyle(.ink).environment(\.colorScheme, .dark)
        .clipped()
    }
}

private struct InviteShareItem: Identifiable {
    let id = UUID(); let owner: String; let image: UIImage; let text: String
}
private struct InviteActivity: UIViewControllerRepresentable {
    let items: [Any]
    let done: () -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in Task { @MainActor in done() } }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
