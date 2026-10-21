import Foundation
import Observation
import RevenueCat

/// Subscriptions through RevenueCat (Android: data/BillingManager.kt and SubscriptionManager.kt),
/// on the same RevenueCat project as Android, so Pro bought on either phone unlocks both once
/// the reader is signed in. RevenueCat knows the reader by their Firebase uid, exactly as Android
/// logs in; the backend's RevenueCat webhook stays the source of truth for the server.
@Observable
final class PurchaseService {
    static let shared = PurchaseService()

    enum Outcome: Equatable {
        case success, cancelled, failure(String)
    }

    /// The entitlement Android uses for Pro.
    static let proEntitlement = "pro"

    private(set) var isConfigured = false
    private(set) var isPro = false
    private(set) var packages: [Package] = []
    private(set) var loadingPackages = false
    private(set) var loadFailed = false

    @ObservationIgnored private var boundUser: String?

    /// Starts RevenueCat when the public App Store key is set (Config/Secrets.xcconfig). Without
    /// it the store simply reports itself unavailable; nothing else changes.
    func configure() {
        guard !isConfigured,
              let key = Bundle.main.object(forInfoDictionaryKey: "OrbitaraRevenueCatKey") as? String,
              key.hasPrefix("appl_")
        else { return }
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: key)
        isConfigured = true
        Task { await refreshCustomer() }
    }

    /// Ties purchases to the Firebase account (Android: BillingManager.bindToUser).
    func bind(uid: String?) async {
        guard isConfigured, let uid, uid != boundUser else { return }
        boundUser = uid
        if let (info, _) = try? await Purchases.shared.logIn(uid) { apply(info) }
    }

    /// Signing out: purchases go back to an anonymous RevenueCat user.
    func signOut() async {
        guard isConfigured, boundUser != nil else { return }
        boundUser = nil
        if let info = try? await Purchases.shared.logOut() { apply(info) } else { isPro = false }
    }

    func refreshCustomer() async {
        guard isConfigured, let info = try? await Purchases.shared.customerInfo() else { return }
        apply(info)
    }

    /// The Pro plans of the current offering: weekly, monthly and annual, in that order.
    func loadPackages() async {
        guard isConfigured else {
            loadFailed = true
            return
        }
        loadingPackages = true
        loadFailed = false
        defer { loadingPackages = false }
        do {
            let offerings = try await Purchases.shared.offerings()
            let order: [PackageType] = [.weekly, .monthly, .annual]
            packages = (offerings.current?.availablePackages ?? [])
                .filter { order.contains($0.packageType) }
                .sorted { (order.firstIndex(of: $0.packageType) ?? 9) < (order.firstIndex(of: $1.packageType) ?? 9) }
            loadFailed = packages.isEmpty
        } catch {
            loadFailed = true
        }
    }

    func purchase(_ package: Package) async -> Outcome {
        guard isConfigured else { return .failure("The store is unavailable. Please reopen Orbitara and try again.") }
        do {
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled { return .cancelled }
            apply(result.customerInfo)
            await AccountState.shared.refresh()
            return isPro ? .success : .failure("Your purchase went through, but Pro isn't showing yet. Try Restore in a moment.")
        } catch {
            if let rc = error as? RevenueCat.ErrorCode, rc == .purchaseCancelledError { return .cancelled }
            return .failure("The purchase didn't go through. You haven't been charged.")
        }
    }

    func restore() async -> Outcome {
        guard isConfigured else { return .failure("The store is unavailable. Please reopen Orbitara and try again.") }
        do {
            let info = try await Purchases.shared.restorePurchases()
            apply(info)
            await AccountState.shared.refresh()
            return isPro ? .success : .failure("No Orbitara Pro purchase was found for this Apple Account.")
        } catch {
            return .failure("We couldn't reach the App Store. Try again in a moment.")
        }
    }

    private func apply(_ info: CustomerInfo) {
        isPro = info.entitlements[Self.proEntitlement]?.isActive == true
    }
}

/// How a plan is billed, in Android's words.
extension Package {
    var billingLine: String {
        switch packageType {
        case .weekly: "Billed every week"
        case .monthly: "Billed every month"
        case .annual: "Billed once a year"
        default: storeProduct.localizedTitle
        }
    }

    var planName: String {
        switch packageType {
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .annual: "Yearly"
        default: storeProduct.localizedTitle
        }
    }
}
