import RevenueCat
import SwiftUI

/// The account's question balance and one-time packs, including extra questions for Pro readers.
struct QuestionStoreView: View {
    var fromAsk = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var statusFocused: Bool
    @State private var store = PurchaseService.shared
    @State private var working = false
    @State private var message: String?
    @State private var showsPro = false
    @State private var proSession: ProfileSessionLease?
    @State private var completedPurchase = false
    @State private var selected: QuestionPack?

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Your questions")
                                .textStyle(.heroHeadline.size(34, lineHeight: 40))
                                .accessibilityAddTraits(.isHeader)
                            Text("Check your balance or add a one-time question pack.")
                                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                        }

                        if AuthService.shared.isSignedIn { QuestionBalanceSummary() }

                        if !AuthService.shared.isSignedIn {
                            Text("Log in from Profile before buying questions.")
                                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                        } else if store.hasPendingQuestionPurchase {
                            pendingPurchase
                        } else if completedPurchase {
                            PrimaryPill(fromAsk ? "Back to Ask" : "Done") { dismiss() }
                        } else {
                            if !AccountPresentation.shared.isPremium,
                               AccountPresentation.shared.walletQuestions != nil {
                                proOption
                            }
                            packChoices
                        }

                        if let message {
                            Text(message).textStyle(.todayBody)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityFocused($statusFocused)
                                .id("question-store-status")
                        }
                        if AuthService.shared.isSignedIn {
                            Button("Check purchases and balance") { checkBalance() }
                                .textStyle(.todayBody).frame(minHeight: 44)
                                .disabled(working || store.checkoutInProgress)
                        }
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 28)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: message) { _, value in
                    guard value != nil else { statusFocused = false; return }
                    withAnimation(OrbitaraMotion.animation(.quick, reduced: reduceMotion)) {
                        scroll.scrollTo("question-store-status", anchor: .bottom)
                    }
                    statusFocused = true
                }
            }
            .background(Color.canvas).tint(.gold)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if canShowCheckout { checkoutFooter }
            }
            .navigationTitle("Questions").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(working) } }
            .sheet(isPresented: $showsPro, onDismiss: closeProPlans) { PaywallView(reason: .questions, fromAsk: fromAsk) }
            .task(id: AuthService.shared.accountKey) {
                let lease = ProfileStore.shared.lease
                if AuthService.shared.isSignedIn {
                    await store.bind(uid: AuthService.shared.accountKey)
                    guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
                    let hadReceipt = store.hasQuestionReceipt
                    let synced = await store.checkPendingQuestions()
                    guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
                    if synced, hadReceipt {
                        completedPurchase = true
                        message = "Your questions are ready."
                    }
                }
                await store.loadPackages()
                guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
                selectAvailablePack()
            }
            .onChange(of: store.questionPackages.keys.sorted()) { selectAvailablePack() }
            .onChange(of: ProfileStore.shared.lease) {
                working = false
                message = nil
                completedPurchase = false
                selected = nil
                proSession = nil
                showsPro = false
            }
        }
        .interactiveDismissDisabled(working)
        .modifier(PaywallTelemetryModifier(surface: .credits, trigger: .credits, entitled: AccountPresentation.shared.isPremium || completedPurchase, converted: completedPurchase))
    }

    private var proOption: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Orbitara Pro").textStyle(.editorialTitle).accessibilityAddTraits(.isHeader)
            Text("\(ProBenefits.questionAllowance), Deep Readings and your full weekly forecast.")
                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let monthly = store.packages.first(where: { $0.packageType == .monthly }) {
                Text("\(monthly.storeProduct.localizedPriceString) per month")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            Button {
                proSession = ProfileStore.shared.lease
                showsPro = true
            } label: {
                HStack(spacing: 10) {
                    Text("View Pro plans").textStyle(.todayBody.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(.gold)
            .disabled(working || store.checkoutInProgress)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.hairline))
    }

    private func closeProPlans() {
        let session = proSession
        proSession = nil
        if let session, ProfileStore.shared.isCurrent(session), AccountState.shared.serverPremium {
            dismiss()
        }
    }

    private var canShowCheckout: Bool {
        AuthService.shared.isSignedIn && !completedPurchase && !store.hasPendingQuestionPurchase && !store.questionPackages.isEmpty
    }
    private var lowestPricePack: QuestionPack? {
        guard !store.loadingPackages else { return nil }
        let quotes = store.questionPackages.values.compactMap { package -> QuestionPackPricing? in
            guard let pack = QuestionPack(rawValue: package.storeProduct.productIdentifier) else { return nil }
            return QuestionPackPricing(pack: pack, amount: package.storeProduct.price, currency: package.storeProduct.currencyCode)
        }
        guard quotes.count == store.questionPackages.count else { return nil }
        return QuestionPackPricing.lowestUnitPrice(quotes)
    }

    private var packChoices: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("One-time question packs").textStyle(.todayBody.weight(.semibold))
                .accessibilityAddTraits(.isHeader).padding(.bottom, 14)
            Hairline()
            ForEach(QuestionPack.allCases) { pack in
                if let package = store.questionPackages[pack.rawValue] {
                    QuestionPackRow(pack: pack, product: package.storeProduct,
                        selected: selected == pack, lowestPrice: lowestPricePack == pack,
                        enabled: !working && !store.checkoutInProgress && !store.loadingPackages) {
                            withAnimation(OrbitaraMotion.animation(.instant, reduced: reduceMotion)) { selected = pack }
                            message = nil
                        }
                    Hairline()
                }
            }
            if store.loadingPackages { ProgressView("Loading prices…").padding(.vertical, 20) }
            else if store.questionPackages.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Question packs aren’t available right now. Please try again shortly.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    Button("Try again") { Task { await store.loadPackages() } }
                        .textStyle(.todayBody).frame(minHeight: 44).disabled(working)
                }
                .padding(.top, 20)
            } else {
                // What readers said about questions, then the early readers' rating (as on Android).
                ReaderVoices(topic: .questions, limit: 2).padding(.top, 22)
            }
        }
    }

    private var checkoutFooter: some View {
        VStack(spacing: 12) {
            Hairline()
            VStack(spacing: 10) {
                ContinueButton(title: store.loadingPackages ? "Loading prices…" : working ? "Confirming purchase…" : buyTitle,
                    enabled: !working && !store.checkoutInProgress && !store.loadingPackages && selectedPackage != nil) {
                        if let selected { buy(selected) }
                    }
                Text((selectedPackage.map { "\($0.storeProduct.localizedPriceString), paid once. " } ?? "Charged once. ") + "Questions are added after payment is confirmed.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 640).padding(.horizontal, 24).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity).background(Color.canvas)
    }

    private var pendingPurchase: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Checking your purchase").textStyle(.todayBody.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if store.questionCheckoutStatus == .notLoaded {
                ProgressView("Checking previous purchases…")
            } else {
                if working { ProgressView("Checking your purchase…") }
                Text(store.questionCheckoutStatus == .unreadable
                     ? "Your saved checkout status couldn't be read. Unlock your iPhone and try again, or contact support before buying another pack."
                     : "A checkout for this account still needs confirmation. Check your purchase before buying another pack.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                Button("Check balance") { checkBalance() }.frame(minHeight: 44).disabled(working || store.checkoutInProgress)
                Button("Contact support") {
                    if let url = URL(string: "mailto:support@myorbitara.app") { openURL(url) }
                }.frame(minHeight: 44)
            }
        }
    }

    private var selectedPackage: Package? { selected.flatMap { store.questionPackages[$0.rawValue] } }
    private var buyTitle: String {
        guard let selected, let package = selectedPackage else { return "Choose a question pack" }
        // The action only; each pack's price is on its own row and in full below the button.
        _ = package
        return "Get \(selected.questions) questions"
    }
    private func selectAvailablePack() {
        if selectedPackage == nil { selected = QuestionPack.allCases.first { store.questionPackages[$0.rawValue] != nil } }
    }

    private func buy(_ pack: QuestionPack) {
        guard !working, !store.checkoutInProgress, !store.loadingPackages else { return }
        working = true
        message = nil
        let lease = ProfileStore.shared.lease
        Task {
            let result = await store.purchaseQuestions(pack)
            guard ProfileStore.shared.isCurrent(lease) else { return }
            working = false
            switch result {
            case .delivered: completedPurchase = true; message = "Your questions are ready."
            case .pending: message = "Your purchase is waiting for confirmation. Check your balance before trying again."
            case .cancelled: break
            case .failure(let text): message = text
            }
        }
    }

    private func checkBalance() {
        guard !working, !store.checkoutInProgress else { return }
        working = true
        let lease = ProfileStore.shared.lease
        let hadReceipt = store.hasQuestionReceipt
        Task {
            let synced = await store.checkPendingQuestions()
            guard ProfileStore.shared.isCurrent(lease) else { return }
            working = false
            if synced, hadReceipt {
                completedPurchase = true
                message = "Your questions are ready."
            } else {
                message = synced ? "Your balance is up to date." : "We couldn’t confirm your questions yet. Please check again shortly, or contact support."
            }
        }
    }
}

private struct QuestionBalanceSummary: View {
    private var account: AccountPresentation { .shared }
    private var proRemaining: String {
        guard account.serverPremium, let remaining = account.dailyQuestionsRemaining else { return "Not confirmed" }
        if let cap = account.dailyQuestionsCap, cap > 0 { return "\(remaining) of \(cap) left" }
        return "\(remaining) left"
    }
    private var availableNow: String {
        if account.isPremium && (!account.serverPremium || account.dailyQuestionsRemaining == nil) { return "Not confirmed" }
        return account.questionsAvailable.map(String.init) ?? "Not confirmed"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LabeledContent("Available now", value: availableNow)
                .textStyle(.todayBody.weight(.semibold))
            if account.isPremium { LabeledContent("Pro today", value: proRemaining).textStyle(.todayBody) }
            LabeledContent("Bought and earned", value: account.walletQuestions.map(String.init) ?? "Not confirmed")
                .textStyle(.todayBody)
            VStack(alignment: .leading, spacing: 8) {
                if account.isPremium {
                    Text("Your daily Pro questions are used first. Unused Pro questions don’t roll over.")
                    if !account.serverPremium || account.dailyQuestionsRemaining == nil {
                        Text("Today's Pro allowance hasn't been confirmed yet. Check your balance again to refresh it.")
                    }
                }
                Text("Bought and earned questions don’t expire.")
            }
            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.ink)
        .accessibilityElement(children: .contain)
    }
}

private struct QuestionPackRow: View {
    let pack: QuestionPack
    let product: StoreProduct
    let selected: Bool
    let lowestPrice: Bool
    let enabled: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var unitPrice: String? {
        QuestionPackPricing(pack: pack, amount: product.price, currency: product.currencyCode)?
            .formattedUnitPrice(using: product.priceFormatter)
    }
    private var spokenLabel: String {
        var value = "\(pack.questions) questions for \(product.localizedPriceString). One-time purchase."
        if let unitPrice { value += " Approximately \(unitPrice) per question." }
        if lowestPrice { value += " Lowest price per question among these packs." }
        return value
    }
    var body: some View {
        Button(action: action) {
            let layout = dynamicTypeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 16))
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(pack.questions) questions")
                        .textStyle(.heroHeadline.size(30, lineHeight: 36))
                        .fixedSize(horizontal: false, vertical: true)
                    if let unitPrice {
                        Text("About \(unitPrice) each").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if lowestPrice {
                        Text("Lowest per question").textStyle(.todayCaption.weight(.semibold)).foregroundStyle(.gold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if dynamicTypeSize < .xxLarge { Spacer(minLength: 0) }
                Text(product.localizedPriceString).textStyle(.todayBody.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.ink)
            .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle().fill(selected ? Color.gold : .clear).frame(width: 3)
                    .padding(.vertical, 12).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraRowPress).disabled(!enabled).opacity(enabled ? 1 : 0.55)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Choose this pack, then use the Buy button to purchase")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
