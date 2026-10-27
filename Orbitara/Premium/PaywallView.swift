import RevenueCat
import SwiftUI

/// Orbitara Pro (Android: ui/premium/PremiumScreen.kt and ProPaywallContent.kt), as an iPhone
/// purchase sheet: what Pro opens, the plans with their real App Store prices, Continue,
/// Restore, and the subscription terms Apple asks every app to show.
struct PaywallView: View {
    /// Why the paywall opened, which picks its headline.
    enum Reason {
        case general, deepReading, intimacy, tarot, questions, palm

        var headline: String {
            switch self {
            case .general: "Your whole sky,\nfully open."
            case .deepReading: "There’s more\nto your question."
            case .intimacy: "Understand how\nyou connect."
            case .tarot: "Explore past, present\nand future together."
            case .questions: "One question.\nA wider perspective."
            case .palm: "Your palm,\na closer reading."
            }
        }

        var line: String {
            switch self {
            case .general: "Keep exploring love, work and what comes next with Orbitara Pro."
            case .deepReading: "Longer answers with more personal context."
            case .intimacy: "Explore your relationship questions with deeper, personal readings."
            case .tarot: "Open the three-card spread, with more ways to explore what’s on your mind."
            case .questions: "Personal answers. No pause between asks."
            case .palm: "Open the life line and mounts chapters alongside your heart and head reading."
            }
        }
    }

    var reason: Reason = .general
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var store = PurchaseService.shared
    @State private var selected: String?
    @State private var working = false
    @State private var message: String?
    @State private var succeeded = false

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FeatureEngraving(name: "phoenix")
                        .frame(height: 130)
                        .frame(maxWidth: .infinity)
                    Eyebrow("Orbitara Pro")
                        .padding(.top, 18)
                    Text(reason.headline)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 38, lineHeight: 43, tracking: -0.4))
                        .foregroundStyle(.ink)
                        .padding(.top, 8)
                    Text(reason.line)
                        .textStyle(.todayBody.size(15, lineHeight: 22))
                        .foregroundStyle(.inkSecondary)
                        .padding(.top, 10)

                    Text("What Pro opens")
                        .textStyle(.ritual.size(20, lineHeight: 26))
                        .foregroundStyle(.ink)
                        .padding(.top, 28)
                    VStack(alignment: .leading, spacing: 12) {
                        feature("text.book.closed", "Deep Readings", "Longer answers with more personal context.")
                        feature("heart", "Intimacy questions", "Explore your relationship questions with deeper, personal readings.")
                        feature("rectangle.portrait.on.rectangle.portrait", "Three-card tarot", "Past, present and future, read together.")
                        feature("circle.circle", "Your full birth chart", "Every planet. All 12 houses.")
                        feature("bubble.left.and.bubble.right", "More questions", "Personal answers. No pause between asks.")
                    }
                    .padding(.top, 14)

                    plans
                        .padding(.top, 28)

                    if let message {
                        Text(message)
                            .textStyle(.todayCaption)
                            .foregroundStyle(succeeded ? Color.ink : Color.red)
                            .padding(.top, 12)
                    }

                    ContinueButton(title: working ? "Opening checkout…" : succeeded ? "Back to Orbitara" : "Continue",
                                   enabled: !working && (succeeded || selectedPackage != nil)) {
                        if succeeded { close() } else { buy() }
                    }
                    .padding(.top, 20)

                    HStack {
                        Button("Restore purchases") { restore() }
                        Spacer()
                        Button("Not now") { close() }
                    }
                    .textStyle(.todayCaption.size(14).weight(.medium))
                    .foregroundStyle(.inkSecondary)
                    .padding(.top, 14)

                    Text("Payment is charged to your Apple Account. A subscription renews automatically unless it is cancelled at least 24 hours before the end of the current period; you can manage or cancel it in Settings. Downloadable birth chart, compatibility and 2027 reports are separate.")
                        .textStyle(.todayCaption.size(11, lineHeight: 15))
                        .foregroundStyle(.inkMuted)
                        .padding(.top, 18)
                    HStack(spacing: 16) {
                        Link("Terms of use", destination: URL(string: "https://myorbitara.app/terms.html")!)
                        Link("Privacy policy", destination: URL(string: "https://myorbitara.app/privacy.html")!)
                    }
                    .textStyle(.todayCaption.size(11))
                    .foregroundStyle(.gold)
                    .padding(.top, 6)
                }
                .padding(24)
            }
            .background(Color.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { close() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
            .task {
                store.configure()
                if store.packages.isEmpty { await store.loadPackages() }
                if selected == nil { selected = (store.packages.first { $0.packageType == .annual } ?? store.packages.first)?.identifier }
            }
        }
        .tint(.gold)
        .interactiveDismissDisabled(working)
        .modifier(PaywallTelemetryModifier(surface: .subscription, trigger: reason.telemetryTrigger, entitled: AccountState.shared.isPremium, converted: succeeded))
        .sensoryFeedback(.success, trigger: succeeded)
    }

    private var selectedPackage: Package? { store.packages.first { $0.identifier == selected } }

    @ViewBuilder
    private var plans: some View {
        if store.loadingPackages {
            HStack(spacing: 10) {
                ProgressView()
                Text("Loading price…").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        } else if store.packages.isEmpty {
            Button {
                Task { await store.loadPackages() }
            } label: {
                Text(store.isConfigured ? "Couldn’t load prices · Try again" : "Prices load from your store account.")
                    .textStyle(.todayCaption.size(14))
                    .foregroundStyle(.inkSecondary)
            }
            .disabled(!store.isConfigured)
        } else {
            VStack(spacing: 10) {
                ForEach(store.packages, id: \.identifier) { package in
                    let isSelected = package.identifier == selected
                    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                    Button {
                        selected = package.identifier
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(package.planName).textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink)
                                Text(package.billingLine).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            }
                            Spacer()
                            Text(package.storeProduct.localizedPriceString)
                                .textStyle(.todayBody.weight(.semibold))
                                .foregroundStyle(.ink)
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? Color.gold : Color.inkMuted)
                        }
                        .padding(16)
                        .background(Color.card, in: shape)
                        .overlay(shape.strokeBorder(isSelected ? Color.gold : Color.hairline, lineWidth: isSelected ? 1.5 : 1))
                    }
                    .buttonStyle(.orbitaraPress)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .sensoryFeedback(.selection, trigger: isSelected)
                }
            }
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(.gold)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                Text(detail).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func buy() {
        guard let package = selectedPackage, !working else { return }
        working = true
        message = nil
        Task {
            let outcome = await store.purchase(package)
            working = false
            switch outcome {
            case .success:
                succeeded = true
                message = "Orbitara Pro is active on your account."
            case .cancelled:
                break
            case .failure(let text):
                message = text
            }
        }
    }

    private func restore() {
        guard !working else { return }
        working = true
        message = nil
        Task {
            let outcome = await store.restore()
            working = false
            switch outcome {
            case .success:
                succeeded = true
                message = "Orbitara Pro is active on your account."
            case .cancelled:
                break
            case .failure(let text):
                message = text
            }
        }
    }
}

extension PaywallView.Reason: Identifiable {
    var id: Self { self }
}

extension PaywallView.Reason {
    var telemetryTrigger: TelemetryTrigger {
        switch self { case .general: .general; case .deepReading: .deepReading; case .intimacy: .intimacy; case .tarot: .tarot; case .questions: .askLimit; case .palm: .palm }
    }
}
