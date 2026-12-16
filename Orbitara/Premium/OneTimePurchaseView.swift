import RevenueCat
import SwiftUI

/// Delivery is confirmed by the backend, never by a local toggle.
struct OneTimePurchaseView: View {
    let product: OneTimeProduct
    let onDelivered: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var store = PurchaseService.shared
    @State private var working = false
    @State private var message: String?
    @State private var delivered = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(product.title).textStyle(.heroHeadline)
                    Text(product.detail).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    if product == .partnerChange, let next = YourPersonStore.shared.nextFreeChangeAt {
                        Text("Or wait for a free change on \(next.formatted(.dateTime.day().month(.wide))).")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                }.listRowBackground(Color.clear)
                Section {
                    if !AuthService.shared.isSignedIn {
                        Text("Log in from Profile before purchasing.")
                    } else if delivered {
                        Text(product == .partnerChange ? "Your change is ready. Return to the editor and tap Save when you’re ready." : product == .compatibilityReport ? "Your report allowance is ready. Return to the preview to open this couple’s report." : "Your report is unlocked. Continue to read it.")
                        Button("Continue") { dismiss(); onDelivered() }
                    } else if store.isPending(product) {
                        Text("Your last checkout is still being confirmed. Check it before buying again.")
                        Button("Check purchase") { check() }.disabled(working)
                        Button("Contact support") {
                            if let url = URL(string: "mailto:support@myorbitara.app") { openURL(url) }
                        }
                    } else if let package = store.productPackages[product.rawValue] {
                        // The price in full beside the button, which names only the action.
                        OneTimePriceLine(price: package.storeProduct.localizedPriceString, detail: product.priceDetail)
                        Button(product.buyTitle) { buy() }
                            .frame(minHeight: 44).disabled(working || store.checkoutInProgress)
                            .accessibilityHint("\(package.storeProduct.localizedPriceString), paid once.")
                    } else if store.loadingPackages {
                        ProgressView("Loading price…")
                    } else {
                        Text("This purchase isn’t available right now. Please try again shortly.")
                        Button("Try again") { Task { await store.loadPackages() } }.disabled(working)
                    }
                    if working { ProgressView("Checking your account…") }
                }.listRowBackground(Color.card)
                if let message {
                    Section { Text(message).textStyle(.todayBody).accessibilityAddTraits(.updatesFrequently) }
                }
                if AuthService.shared.isSignedIn && !delivered {
                    Section { Button("Check purchases") { check() }.disabled(working) }
                    if !product.isConsumable {
                        Section { Button("Restore purchases") { restore() }.disabled(working) }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Color.canvas).tint(.gold)
            .navigationTitle(product.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.disabled(working) } }
            .task(id: AuthService.shared.accountKey) {
                if AuthService.shared.isSignedIn {
                    await store.bind(uid: AuthService.shared.accountKey)
                    check()
                }
                await store.loadPackages()
            }
            .onChange(of: AuthService.shared.accountKey) { delivered = false; message = nil }
        }
        .interactiveDismissDisabled(working)
        .modifier(PaywallTelemetryModifier(surface: product.telemetrySurface, trigger: .other, entitled: delivered, converted: delivered))
    }

    private func buy() {
        working = true
        message = nil
        let uid = AuthService.shared.accountKey
        Task {
            let result = await store.purchaseProduct(product)
            defer { working = false }
            guard uid == AuthService.shared.accountKey else { return }
            switch result {
            // Paid and delivered: straight back to what was bought, no extra tap.
            case .delivered: dismiss(); onDelivered()
            case .pending: message = "Your payment is still being confirmed. Tap Check purchase in a minute."
            case .cancelled: break
            case .failure(let text): message = text
            }
        }
    }

    private func check() {
        guard !working else { return }
        working = true
        let uid = AuthService.shared.accountKey
        Task {
            let ready = await store.checkProduct(product)
            defer { working = false }
            guard uid == AuthService.shared.accountKey else { return }
            delivered = ready
            if !ready { message = store.isPending(product) ? "We haven’t received this payment yet. Check again in a minute, or contact support if you were charged." : nil }
        }
    }

    private func restore() {
        guard !working else { return }
        working = true
        let uid = AuthService.shared.accountKey
        Task {
            let ready = await store.restoreProduct(product)
            defer { working = false }
            guard uid == AuthService.shared.accountKey else { return }
            delivered = ready
            message = ready ? nil : "We couldn’t confirm this report purchase. Check that you’re using the same Apple Account and Orbitara account, then try again when you’re online."
        }
    }
}

/// The price of a one-time purchase, beside its button (Android: OneTimePriceLine): "₹449, paid
/// once." in ink, then what it buys. The button names only the action.
struct OneTimePriceLine: View {
    let price: String?
    let detail: String?

    var body: some View {
        if price != nil || !(detail ?? "").isEmpty {
            (Text(price ?? "").fontWeight(.semibold).foregroundColor(Color.ink)
                + Text(price == nil ? "" : ", paid once." + ((detail ?? "").isEmpty ? "" : " "))
                + Text(detail ?? ""))
                .textStyle(.todayCaption.size(13, lineHeight: 18))
                .monospacedDigit()
                .foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
