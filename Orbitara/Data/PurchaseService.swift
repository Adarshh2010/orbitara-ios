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
    private var proEntitled = false
    private var natalEntitled = false
    private var hasCurrentAccount: Bool {
        AuthService.shared.isSignedIn && boundUser == AuthService.shared.accountKey &&
            isConfigured && Purchases.shared.appUserID == boundUser
    }
    var isPro: Bool { hasCurrentAccount && proEntitled }
    var hasNatalChartAccess: Bool { hasCurrentAccount && natalEntitled }
    private(set) var packages: [Package] = []
    private(set) var loadingPackages = false
    private(set) var loadFailed = false
    private(set) var questionPackages: [String: Package] = [:]
    private(set) var productPackages: [String: Package] = [:]
    private(set) var checkoutInProgress = false
    private var generation = UUID()
    private var pendingQuestion: PendingQuestion?
    private var pendingProducts: [String: PendingProduct] = [:]

    struct PendingProduct: Codable {
        let uid: String
        let product: OneTimeProduct
        let previousBalance: Int
    }

    private func productKey(_ uid: String, _ product: OneTimeProduct) -> String {
        "orbitara.oneTime.pending." + uid + "." + product.rawValue
    }

    /// Forget device retry metadata only after Firebase confirms account deletion.
    func clearAccount(uid: String) {
        UserDefaults.standard.removeObject(forKey: Self.pendingKey(uid))
        for product in OneTimeProduct.allCases {
            UserDefaults.standard.removeObject(forKey: productKey(uid, product))
        }
        if pendingQuestion?.uid == uid { pendingQuestion = nil }
        pendingProducts = pendingProducts.filter { $0.value.uid != uid }
    }

    private func loadPendingProducts() {
        let uid = AuthService.shared.accountKey
        pendingProducts = Dictionary(uniqueKeysWithValues: OneTimeProduct.allCases.compactMap { product in
            guard let data = UserDefaults.standard.data(forKey: productKey(uid, product)),
                  let receipt = try? JSONDecoder().decode(PendingProduct.self, from: data), receipt.uid == uid else { return nil }
            return (product.rawValue, receipt)
        })
    }

    func isPending(_ product: OneTimeProduct) -> Bool {
        pendingProducts[product.rawValue]?.uid == AuthService.shared.accountKey
    }

    private func forgetPending(_ product: OneTimeProduct, uid: String) {
        UserDefaults.standard.removeObject(forKey: productKey(uid, product))
        if uid == AuthService.shared.accountKey { pendingProducts.removeValue(forKey: product.rawValue) }
    }

    private func productBalance(_ product: OneTimeProduct) -> Int {
        switch product {
        case .compatibilityReport: AccountState.shared.compatibilityReportsAvailable ?? 0
        case .partnerChange: YourPersonStore.shared.changeCredits
        case .natalChart: AccountState.shared.natalChartUnlocked ? 1 : 0
        case .year2027: AccountState.shared.forecast2027Unlocked ? 1 : 0
        }
    }

    private func refreshProductBalance(_ product: OneTimeProduct) async -> Bool {
        switch product {
        case .compatibilityReport, .natalChart, .year2027: await AccountState.shared.refresh()
        case .partnerChange: await YourPersonStore.shared.refresh()
        }
    }

    /// StoreKit restores durable purchases; consumable delivery is reconciled by the server.
    func restoreProduct(_ product: OneTimeProduct) async -> Bool {
        guard !product.isConsumable, isConfigured, AuthService.shared.isSignedIn, !checkoutInProgress else { return false }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey else { return false }
        do {
            let info = try await Purchases.shared.restorePurchases()
            guard uid == AuthService.shared.accountKey else { return false }
            apply(info)
            return await checkProduct(product)
        } catch { return false }
    }

    /// Checks server delivery without spending a report or changing a person.
    @discardableResult
    func checkProduct(_ product: OneTimeProduct) async -> Bool {
        loadPendingProducts()
        let uid = AuthService.shared.accountKey
        guard AuthService.shared.isSignedIn, await AccountState.shared.syncPurchases(),
              uid == AuthService.shared.accountKey,
              await refreshProductBalance(product), uid == AuthService.shared.accountKey else { return false }
        if let pending = pendingProducts[product.rawValue] {
            guard productBalance(product) >= pending.previousBalance + 1 else { return false }
            forgetPending(product, uid: uid)
            Telemetry.shared.record(.unlocked(product.telemetrySurface), owner: uid)
        }
        return productBalance(product) > 0 || (product == .partnerChange && YourPersonStore.shared.changesLeft > 0)
    }

    func purchaseProduct(_ product: OneTimeProduct) async -> QuestionOutcome {
        guard !AdminPreviewStore.shared.isActive else { return .failure("Turn off local preview mode before making a purchase.") }
        guard isConfigured, AuthService.shared.isSignedIn else { return .failure("Sign in before purchasing.") }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        loadPendingProducts()
        guard !isPending(product) else { return .pending }
        guard let package = productPackages[product.rawValue] else { return .failure("This purchase is unavailable right now. Please try again shortly.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey,
              await refreshProductBalance(product), uid == AuthService.shared.accountKey else {
            return .failure("Couldn’t check your account. Please try again when you’re online.")
        }
        if productBalance(product) > 0 || (product == .partnerChange && YourPersonStore.shared.changesLeft > 0) { return .delivered }
        let pending = PendingProduct(uid: uid, product: product, previousBalance: productBalance(product))
        // Persist BEFORE opening checkout: a process exit after payment cannot invite a second purchase.
        guard let data = try? JSONEncoder().encode(pending) else { return .failure("Couldn’t start checkout. Please try again.") }
        UserDefaults.standard.set(data, forKey: productKey(uid, product))
        pendingProducts[product.rawValue] = pending
        do {
            Telemetry.checkout(package.storeProduct, surface: product.telemetrySurface, completed: false, owner: uid)
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled {
                Telemetry.shared.record(.purchaseFailed(product.telemetrySurface, reason: .cancelled), owner: uid)
                forgetPending(product, uid: uid)
                return .cancelled
            }
            guard uid == AuthService.shared.accountKey else { return .pending }
            Telemetry.checkout(package.storeProduct, surface: product.telemetrySurface, completed: true, owner: uid)
            apply(result.customerInfo)
            return await checkProduct(product) ? .delivered : .pending
        } catch {
            if let rc = error as? RevenueCat.ErrorCode, rc == .purchaseCancelledError {
                Telemetry.shared.record(.purchaseFailed(product.telemetrySurface, reason: .cancelled), owner: uid)
                forgetPending(product, uid: uid)
                return .cancelled
            }
            // An ambiguous store response must be checked before another charge is offered.
            Telemetry.shared.record(.purchaseFailed(product.telemetrySurface, reason: .store), owner: uid)
            Telemetry.shared.report(.purchase, .store, owner: uid)
            return .pending
        }
    }

    struct PendingQuestion: Codable {
        let uid: String
        let previousBalance: Int
        let questions: Int
    }

    enum QuestionOutcome {
        case delivered, pending, cancelled, failure(String)
    }

    var pendingQuestionCount: Int {
        pendingQuestion?.uid == AuthService.shared.accountKey ? pendingQuestion?.questions ?? 0 : 0
    }

    private static func pendingKey(_ uid: String) -> String { "orbitara.questionPurchase.pending." + uid }

    private func loadPendingQuestion() {
        pendingQuestion = UserDefaults.standard.data(forKey: Self.pendingKey(AuthService.shared.accountKey))
            .flatMap { try? JSONDecoder().decode(PendingQuestion.self, from: $0) }
    }

    private var boundUser: String?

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
        guard isConfigured, let uid, (uid != boundUser || Purchases.shared.appUserID != uid) else { return }
        generation = UUID()
        let epoch = generation
        proEntitled = false
        natalEntitled = false
        loadPendingQuestion()
        loadPendingProducts()
        if let (info, _) = try? await Purchases.shared.logIn(uid),
           epoch == generation, uid == AuthService.shared.accountKey {
            boundUser = uid
            apply(info)
        }
    }

    /// Signing out: purchases go back to an anonymous RevenueCat user.
    func signOut() async {
        generation = UUID()
        let hadBoundUser = boundUser != nil
        boundUser = nil
        pendingQuestion = nil
        pendingProducts = [:]
        proEntitled = false
        natalEntitled = false
        guard isConfigured, hadBoundUser else { return }
        _ = try? await Purchases.shared.logOut()
    }

    func refreshCustomer() async {
        let epoch = generation
        let uid = AuthService.shared.accountKey
        guard isConfigured, boundUser == uid,
              let info = try? await Purchases.shared.customerInfo(),
              epoch == generation, uid == AuthService.shared.accountKey else { return }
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
            let all = offerings.all.values.flatMap { $0.availablePackages }
            productPackages = Dictionary(all.compactMap { package in
                OneTimeProduct(rawValue: package.storeProduct.productIdentifier).map { ($0.rawValue, package) }
            }, uniquingKeysWith: { first, _ in first })
            questionPackages = Dictionary(all.compactMap { package in
                QuestionPack(rawValue: package.storeProduct.productIdentifier).map { ($0.rawValue, package) }
            }, uniquingKeysWith: { first, _ in first })
            let order: [PackageType] = [.weekly, .monthly, .annual]
            packages = (offerings.current?.availablePackages ?? [])
                .filter { order.contains($0.packageType) }
                .sorted { (order.firstIndex(of: $0.packageType) ?? 9) < (order.firstIndex(of: $1.packageType) ?? 9) }
            loadFailed = packages.isEmpty
        } catch {
            loadFailed = true
        }
    }

    /// A completed store receipt stays pending until the server shows its questions.
    func purchaseQuestions(_ pack: QuestionPack) async -> QuestionOutcome {
        guard !AdminPreviewStore.shared.isActive else { return .failure("Turn off local preview mode before making a purchase.") }
        guard isConfigured, AuthService.shared.isSignedIn else { return .failure("Sign in before buying questions.") }
        guard !AccountState.shared.isPremium else { return .failure("Your Pro plan already includes questions.") }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        loadPendingQuestion()
        guard pendingQuestion == nil else { return .pending }
        guard let package = questionPackages[pack.rawValue] else { return .failure("This pack is unavailable right now. Please try again shortly.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey else { return .failure("Couldn’t connect to your account. Please try again.") }
        guard await AccountState.shared.refresh(), uid == AuthService.shared.accountKey, let before = AccountState.shared.walletQuestions else {
            return .failure("Couldn’t check your balance. Please try again when you’re online.")
        }
        guard !AccountState.shared.isPremium else { return .failure("Your Pro plan already includes questions.") }
        do {
            Telemetry.checkout(package.storeProduct, surface: .credits, completed: false, owner: uid)
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled { Telemetry.shared.record(.purchaseFailed(.credits, reason: .cancelled), owner: uid); return .cancelled }
            Telemetry.checkout(package.storeProduct, surface: .credits, completed: true, owner: uid)
            let receipt = PendingQuestion(uid: uid, previousBalance: before, questions: pack.questions)
            if let data = try? JSONEncoder().encode(receipt) {
                UserDefaults.standard.set(data, forKey: Self.pendingKey(uid))
            }
            guard uid == AuthService.shared.accountKey else { return .pending }
            pendingQuestion = receipt
            apply(result.customerInfo)
            return await checkPendingQuestions() ? .delivered : .pending
        } catch {
            if let rc = error as? RevenueCat.ErrorCode, rc == .purchaseCancelledError { Telemetry.shared.record(.purchaseFailed(.credits, reason: .cancelled), owner: uid); return .cancelled }
            Telemetry.shared.record(.purchaseFailed(.credits, reason: .store), owner: uid)
            Telemetry.shared.report(.purchase, .store, owner: uid)
            return .failure("Couldn’t confirm the purchase. Check your balance before trying again.")
        }
    }

    /// Safe to retry: /sync-purchases credits each store transaction only once.
    @discardableResult
    func checkPendingQuestions() async -> Bool {
        loadPendingQuestion()
        let uid = AuthService.shared.accountKey
        guard await AccountState.shared.syncPurchases(), uid == AuthService.shared.accountKey else { return false }
        guard let receipt = pendingQuestion, receipt.uid == uid else { return true }
        guard let balance = AccountState.shared.walletQuestions,
              balance >= receipt.previousBalance + receipt.questions else { return false }
        UserDefaults.standard.removeObject(forKey: Self.pendingKey(uid))
        pendingQuestion = nil
        Telemetry.shared.record(.unlocked(.credits), owner: uid)
        return true
    }

    func purchase(_ package: Package) async -> Outcome {
        guard !AdminPreviewStore.shared.isActive else { return .failure("Turn off local preview mode before making a purchase.") }
        guard isConfigured else { return .failure("The store is unavailable. Please reopen Orbitara and try again.") }
        guard AuthService.shared.isSignedIn else { return .failure("Sign in before purchasing Pro.") }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey else {
            return .failure("Couldn’t connect to your account. Please try again.")
        }
        do {
            Telemetry.checkout(package.storeProduct, surface: .subscription, completed: false, owner: uid)
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled { Telemetry.shared.record(.purchaseFailed(.subscription, reason: .cancelled), owner: uid); return .cancelled }
            guard uid == AuthService.shared.accountKey else { return .failure("Your account changed. Sign back in to check your purchase.") }
            Telemetry.checkout(package.storeProduct, surface: .subscription, completed: true, owner: uid)
            apply(result.customerInfo)
            await AccountState.shared.syncPurchases()
            if isPro { Telemetry.shared.record(.unlocked(.subscription), owner: uid) }
            return isPro ? .success : .failure("Your purchase went through, but Pro isn't showing yet. Try Restore in a moment.")
        } catch {
            if let rc = error as? RevenueCat.ErrorCode, rc == .purchaseCancelledError { Telemetry.shared.record(.purchaseFailed(.subscription, reason: .cancelled), owner: uid); return .cancelled }
            Telemetry.shared.record(.purchaseFailed(.subscription, reason: .store), owner: uid)
            Telemetry.shared.report(.purchase, .store, owner: uid)
            return .failure("The purchase didn't go through. You haven't been charged.")
        }
    }

    func restore() async -> Outcome {
        guard isConfigured else { return .failure("The store is unavailable. Please reopen Orbitara and try again.") }
        guard AuthService.shared.isSignedIn else { return .failure("Sign in before restoring purchases.") }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey else {
            return .failure("Couldn’t connect to your account. Please try again.")
        }
        do {
            let info = try await Purchases.shared.restorePurchases()
            guard uid == AuthService.shared.accountKey else { return .failure("Your account changed. Sign back in to restore purchases.") }
            apply(info)
            await AccountState.shared.syncPurchases()
            Telemetry.shared.record(.restored(succeeded: isPro || hasNatalChartAccess, entitlements: info.entitlements.active.count), owner: uid)
            return isPro ? .success : .failure("No Orbitara Pro purchase was found for this Apple Account.")
        } catch {
            Telemetry.shared.record(.restored(succeeded: false, entitlements: 0), owner: uid)
            Telemetry.shared.report(.restore, .store, owner: uid)
            return .failure("We couldn't reach the App Store. Try again in a moment.")
        }
    }

    private func apply(_ info: CustomerInfo) {
        proEntitled = info.entitlements[Self.proEntitlement]?.isActive == true
        natalEntitled = info.entitlements["natal_chart"]?.isActive == true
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
