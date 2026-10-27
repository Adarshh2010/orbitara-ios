import RevenueCat
import SwiftUI

/// One-time packs for readers who prefer questions without a subscription.
struct QuestionStoreView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var store = PurchaseService.shared
    @State private var working = false
    @State private var message: String?
    @State private var showsPro = false
    @State private var completedPurchase = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("A few more questions.").textStyle(.heroHeadline.size(34, lineHeight: 40))
                    Text("One purchase. No subscription.").textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    LabeledContent("Questions left", value: AccountState.shared.questionsAvailable.map(String.init) ?? "—")
                }.listRowBackground(Color.clear)

                if !AuthService.shared.isSignedIn {
                    Section { Text("Log in from Profile before buying questions.") }
                } else if AccountState.shared.isPremium {
                    Section { Text("Your Pro plan already includes questions. You don’t need a pack.") }
                } else if store.pendingQuestionCount > 0 {
                    Section("Checking your purchase") {
                        Text("Your purchase went through. We’re waiting for your questions to appear in your balance. Check again before buying another pack.")
                        Button("Check balance") { checkBalance() }.disabled(working)
                        Button("Contact support") {
                            if let url = URL(string: "mailto:support@myorbitara.app") { openURL(url) }
                        }
                    }.listRowBackground(Color.card)
                } else {
                    Section {
                        ForEach(QuestionPack.allCases) { pack in
                            if let package = store.questionPackages[pack.rawValue] {
                                Button { buy(pack) } label: {
                                    HStack(spacing: 16) {
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text("\(pack.questions) questions").textStyle(.todayBody.weight(.semibold))
                                            Text("One-time purchase").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                        }
                                        Spacer()
                                        Text(package.storeProduct.localizedPriceString).textStyle(.todayBody.weight(.medium))
                                    }
                                    .foregroundStyle(.ink).frame(minHeight: 44)
                                }
                                .disabled(working || store.checkoutInProgress)
                                .accessibilityLabel("Buy \(pack.questions) questions for \(package.storeProduct.localizedPriceString). One-time purchase.")
                            }
                        }
                        if store.loadingPackages { ProgressView("Loading prices…") }
                        else if store.questionPackages.isEmpty {
                            Text("Question packs aren’t available right now. Please try again shortly.")
                            Button("Try again") { Task { await store.loadPackages() } }.disabled(working)
                        }
                    }.listRowBackground(Color.card)
                    Section {
                        Button("Explore Orbitara Pro") { showsPro = true }.disabled(working)
                    } footer: {
                        Text("For regular readings, compare Pro before choosing a pack.")
                    }
                }
                if let message {
                    Section { Text(message).textStyle(.todayBody).accessibilityAddTraits(.updatesFrequently) }
                        .listRowBackground(Color.card)
                }
                if AuthService.shared.isSignedIn {
                    Section { Button("Check purchases and balance") { checkBalance() }.disabled(working) }
                }
            }
            .scrollContentBackground(.hidden).background(Color.canvas).tint(.gold)
            .navigationTitle("More questions").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(working) } }
            .sheet(isPresented: $showsPro) { PaywallView(reason: .questions) }
            .task(id: AuthService.shared.accountKey) {
                if AuthService.shared.isSignedIn {
                    await store.bind(uid: AuthService.shared.accountKey)
                    _ = await store.checkPendingQuestions()
                }
                await store.loadPackages()
            }
            .onChange(of: AuthService.shared.accountKey) { message = nil; completedPurchase = false }
        }
        .interactiveDismissDisabled(working)
        .modifier(PaywallTelemetryModifier(surface: .credits, trigger: .credits, entitled: AccountState.shared.isPremium || store.pendingQuestionCount > 0, converted: completedPurchase || store.pendingQuestionCount > 0))
    }

    private func buy(_ pack: QuestionPack) {
        working = true
        message = nil
        let uid = AuthService.shared.accountKey
        Task {
            let result = await store.purchaseQuestions(pack)
            defer { working = false }
            guard uid == AuthService.shared.accountKey else { return }
            switch result {
            case .delivered: completedPurchase = true; message = "Your questions are ready."
            case .pending: message = "Your purchase is waiting for confirmation. Check your balance before trying again."
            case .cancelled: break
            case .failure(let text): message = text
            }
        }
    }

    private func checkBalance() {
        working = true
        let uid = AuthService.shared.accountKey
        Task {
            let synced = await store.checkPendingQuestions()
            defer { working = false }
            guard uid == AuthService.shared.accountKey else { return }
            message = synced ? "Your balance is up to date." : "We couldn’t confirm your questions yet. Please check again shortly, or contact support."
        }
    }
}
