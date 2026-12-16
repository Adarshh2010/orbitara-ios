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
        case success, pending, cancelled, failure(String)
    }

    enum RestoreOutcome: Equatable {
        case restored(isPro: Bool, syncing: Bool)
        case noPurchases, cancelled, failure(String)

        var message: String? {
            switch self {
            case .restored(_, true): "The store found your purchases. Your account is still syncing."
            case .restored: "Your purchases have been restored."
            case .noPurchases: "No Orbitara purchases were found for this Apple Account."
            case .cancelled: nil
            case .failure(let message): message
            }
        }
    }

    /// The entitlement names Android (PREMIUM_ENTITLEMENT_ID) and the server accept for Pro.
    static let proEntitlements = ["pro", "Astrocat Pro"]
    /// The server's NATAL_CHART_ENTITLEMENT_ID default.
    static let natalEntitlements = ["natal_chart", "natal_chart_lifetime"]
    /// Pro plan ids, for plans the current offering does not carry (Android: SubscriptionManager).
    private static let planProducts: [String: PackageType] = [
        "orbitara_pro_weekly": .weekly, "orbitara_pro_monthly": .monthly, "orbitara_pro_annual": .annual,
    ]
    /// Marks a package built straight from an App Store product rather than taken from an offering.
    private static let storeOffering = "orbitara.store"
    /// A checkout the store never recorded is released after this long, so a closed app or a
    /// declined payment can't lock a report away for good.
    private static let pendingGrace: TimeInterval = 30 * 60

    private(set) var isConfigured = false
    private var proEntitled = false
    private var storeProRecorded = false
    private var natalEntitled = false
    private var hasCurrentAccount: Bool {
        AuthService.shared.isSignedIn && boundUser == AuthService.shared.accountKey &&
            isConfigured && Purchases.shared.appUserID == boundUser
    }
    var isPro: Bool { hasCurrentAccount && proEntitled }
    private var pendingProPurchase: (owner: String, askStart: ProductEvent.AskProStart?)?
    var needsProActivation: Bool {
        AuthService.shared.isSignedIn && !AccountState.shared.serverPremium &&
            ((hasCurrentAccount && storeProRecorded) || pendingProPurchase?.owner == AuthService.shared.accountKey)
    }
    static let proActivationMessage = "The store confirmed your subscription. Check Pro access to finish syncing your account."
    var hasNatalChartAccess: Bool { hasCurrentAccount && natalEntitled }
    private(set) var packages: [Package] = []
    private(set) var excludedFreeTrialPlans = false
    /// True once Apple confirms this Apple Account can still start the yearly plan's free trial.
    /// Apple applies the trial by itself at checkout; the paywall only names it when it is sure.
    private(set) var annualTrialEligible = false
    private(set) var loadingPackages = false
    private(set) var loadFailed = false
    private(set) var questionPackages: [String: Package] = [:]
    private(set) var productPackages: [String: Package] = [:]
    private(set) var checkoutInProgress = false
    private var generation = UUID()
    @ObservationIgnored private let questionCheckout = QuestionCheckout.live()
    private var pendingProducts: [String: PendingProduct] = [:]

    struct PendingProduct: Codable {
        let uid: String
        let product: OneTimeProduct
        let previousBalance: Int
        /// The store's transactions for this product before checkout. Nil when they couldn't be read.
        var previousTransactions: Set<String>? = nil
        var startedAt: Date? = nil
    }

    private func productKey(_ uid: String, _ product: OneTimeProduct) -> String {
        "orbitara.oneTime.pending." + uid + "." + product.rawValue
    }

    /// Forget device retry metadata only after Firebase confirms account deletion.
    func clearAccount(uid: String) {
        UserDefaults.standard.removeObject(forKey: QuestionCheckout.legacyKey(uid))
        questionCheckout.eraseAccount(owner: uid)
        for product in OneTimeProduct.allCases {
            UserDefaults.standard.removeObject(forKey: productKey(uid, product))
        }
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
            guard productBalance(product) >= pending.previousBalance + 1 else {
                // Paid and not delivered yet stays pending. A checkout the store never recorded
                // (the app closed on the payment sheet) is let go once it is old enough.
                if let started = pending.startedAt, Date().timeIntervalSince(started) > Self.pendingGrace,
                   !(await storeRecorded(product, since: pending)), uid == AuthService.shared.accountKey {
                    forgetPending(product, uid: uid)
                }
                return false
            }
            forgetPending(product, uid: uid)
            Telemetry.shared.record(.unlocked(product.telemetrySurface), owner: uid)
        }
        return productBalance(product) > 0 || (product == .partnerChange && YourPersonStore.shared.changesLeft > 0)
    }

    /// This product's store transactions, read fresh from RevenueCat. Nil when they can't be read.
    private func storeTransactions(_ product: String) async -> Set<String>? {
        guard hasCurrentAccount, let info = try? await Purchases.shared.customerInfo(fetchPolicy: .fetchCurrent),
              hasCurrentAccount else { return nil }
        return Set(info.nonSubscriptions.filter { $0.productIdentifier == product }.map(\.transactionIdentifier))
    }

    /// Whether the store holds a transaction for this product made since checkout opened.
    /// Unknown counts as recorded, so a checkout is never let go on a guess.
    private func storeRecorded(_ product: OneTimeProduct, since pending: PendingProduct) async -> Bool {
        guard let before = pending.previousTransactions, let now = await storeTransactions(product.rawValue) else { return true }
        return !now.subtracting(before).isEmpty
    }

    /// RevenueCat errors that mean the App Store itself said no. A network or server error after
    /// payment is not one of them: the charge may have gone through and is still being posted.
    private static func storeDeclined(_ error: Error) -> String? {
        guard let code = error as? RevenueCat.ErrorCode else { return nil }
        switch code {
        case .purchaseNotAllowedError:
            return "Purchases aren't allowed on this iPhone. Check your Screen Time and App Store settings."
        case .productNotAvailableForPurchaseError, .purchaseInvalidError, .ineligibleError:
            return "This isn't available from your App Store account right now. Please try again later."
        case .paymentPendingError:
            return "Your purchase is waiting for approval. It will unlock here as soon as it's approved."
        case .storeProblemError:
            return "The App Store didn't finish the purchase. Please try again."
        default:
            return nil
        }
    }

    /// Products bought from an offering go through the offering, so RevenueCat can attribute them.
    /// With a coupon, the purchase is made on its signed App Store promotional offer, so the store
    /// charges the price the page showed.
    private func buy(_ package: Package, offer: PromotionalOffer? = nil) async throws -> PurchaseResultData {
        if package.presentedOfferingContext.offeringIdentifier == Self.storeOffering {
            if let offer { return try await Purchases.shared.purchase(product: package.storeProduct, promotionalOffer: offer) }
            return try await Purchases.shared.purchase(product: package.storeProduct)
        }
        if let offer { return try await Purchases.shared.purchase(package: package, promotionalOffer: offer) }
        return try await Purchases.shared.purchase(package: package)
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
        let pending = PendingProduct(uid: uid, product: product, previousBalance: productBalance(product),
                                     previousTransactions: await storeTransactions(product.rawValue), startedAt: Date())
        guard uid == AuthService.shared.accountKey else { return .failure("Your account changed. Please try again.") }
        // Persist BEFORE opening checkout: a process exit after payment cannot invite a second purchase.
        guard let data = try? JSONEncoder().encode(pending) else { return .failure("Couldn’t start checkout. Please try again.") }
        UserDefaults.standard.set(data, forKey: productKey(uid, product))
        pendingProducts[product.rawValue] = pending
        do {
            Telemetry.checkout(package.storeProduct, surface: product.telemetrySurface, completed: false, owner: uid)
            let result = try await buy(package)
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
            Telemetry.shared.record(.purchaseFailed(product.telemetrySurface, reason: .store), owner: uid)
            Telemetry.shared.report(.purchase, .store, owner: uid)
            guard uid == AuthService.shared.accountKey else { return .pending }
            // Already owned (a durable report bought before): the server check delivers it.
            if let rc = error as? RevenueCat.ErrorCode, rc == .productAlreadyPurchasedError {
                return await checkProduct(product) ? .delivered : .pending
            }
            // The App Store said no and recorded nothing: no charge, so the reader may try again.
            // Anything ambiguous stays pending and is checked before another charge is offered.
            if let declined = Self.storeDeclined(error), !(await storeRecorded(product, since: pending)),
               uid == AuthService.shared.accountKey {
                forgetPending(product, uid: uid)
                return .failure(declined)
            }
            return await checkProduct(product) ? .delivered : .pending
        }
    }

    typealias QuestionOutcome = QuestionCheckout.Outcome

    var questionCheckoutStatus: QuestionCheckout.Status { questionCheckout.status(owner: AuthService.shared.accountKey) }
    var hasPendingQuestionPurchase: Bool { questionCheckout.needsCheck(owner: AuthService.shared.accountKey) }
    var hasQuestionReceipt: Bool { questionCheckout.receipt(owner: AuthService.shared.accountKey) != nil }

    private func loadPendingQuestion() {
        questionCheckout.reload(owner: AuthService.shared.accountKey)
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
        storeProRecorded = false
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
        pendingProducts = [:]
        proEntitled = false
        storeProRecorded = false
        natalEntitled = false
        CouponStore.shared.clear()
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
        let offerings = try? await Purchases.shared.offerings()
        let all = offerings?.all.values.flatMap { $0.availablePackages } ?? []
        var products = Dictionary(all.compactMap { package in
            OneTimeProduct(rawValue: package.storeProduct.productIdentifier).map { ($0.rawValue, package) }
        }, uniquingKeysWith: { first, _ in first })
        var questions = Dictionary(all.compactMap { package in
            QuestionPack(rawValue: package.storeProduct.productIdentifier).map { ($0.rawValue, package) }
        }, uniquingKeysWith: { first, _ in first })
        let order: [PackageType] = [.weekly, .monthly, .annual]
        var plans = (offerings?.current?.availablePackages ?? []).filter { order.contains($0.packageType) }

        // Products set up in App Store Connect and RevenueCat but not attached to an offering are
        // still sold, so ask the store for them directly (Android: BillingManager.fetchMissingFromStore).
        // Without this a report missing from the offering showed "unavailable" for good.
        let missing = OneTimeProduct.allCases.map(\.rawValue).filter { products[$0] == nil }
            + QuestionPack.allCases.map(\.rawValue).filter { questions[$0] == nil }
            + Self.planProducts.filter { plan in !plans.contains { $0.packageType == plan.value } }.map(\.key)
        if !missing.isEmpty {
            for product in await Purchases.shared.products(missing) {
                let id = product.productIdentifier
                let type = Self.planProducts[id] ?? .custom
                let package = Package(identifier: id, packageType: type, storeProduct: product,
                                      offeringIdentifier: Self.storeOffering, webCheckoutUrl: nil)
                if OneTimeProduct(rawValue: id) != nil, products[id] == nil { products[id] = package }
                if QuestionPack(rawValue: id) != nil, questions[id] == nil { questions[id] = package }
                if type != .custom, !plans.contains(where: { $0.packageType == type }) { plans.append(package) }
            }
        }
        // A failed load keeps what an earlier one found.
        // Only the yearly plan may carry a free trial; a trial found on another plan keeps that
        // plan off the paywall rather than starting an offer the page never mentioned.
        let paidPlans = plans.filter { $0.packageType == .annual || $0.storeProduct.introductoryDiscount?.paymentMode != .freeTrial }
        let excludedTrials = paidPlans.count != plans.count
        if offerings != nil || !products.isEmpty { productPackages = products }
        if offerings != nil || !questions.isEmpty { questionPackages = questions }
        if offerings != nil || !paidPlans.isEmpty || excludedTrials {
            packages = paidPlans.sorted { (order.firstIndex(of: $0.packageType) ?? 9) < (order.firstIndex(of: $1.packageType) ?? 9) }
            excludedFreeTrialPlans = excludedTrials
        }
        if let annual = packages.first(where: { $0.packageType == .annual })?.storeProduct,
           annual.introductoryDiscount?.paymentMode == .freeTrial {
            let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(product: annual)
            annualTrialEligible = eligibility == .eligible
        } else {
            annualTrialEligible = false
        }
        loadFailed = packages.isEmpty
        // Which coupons the store offers this account, from the same plans (Android: on product load).
        await CouponStore.shared.refresh(annual: packages.first { $0.packageType == .annual }?.storeProduct,
                                         monthly: packages.first { $0.packageType == .monthly }?.storeProduct)
    }

    /// Recovery is durable before StoreKit opens, and stays pending until server delivery.
    func purchaseQuestions(_ pack: QuestionPack) async -> QuestionOutcome {
        guard !AdminPreviewStore.shared.isActive else { return .failure("Turn off local preview mode before making a purchase.") }
        guard isConfigured, AuthService.shared.isSignedIn else { return .failure("Sign in before buying questions.") }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        guard let package = questionPackages[pack.rawValue] else { return .failure("This pack is unavailable right now. Please try again shortly.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        let lease = ProfileStore.shared.lease
        await bind(uid: uid)
        let current = { self.boundUser == uid && Purchases.shared.appUserID == uid &&
            AuthService.shared.isSignedIn && ProfileStore.shared.isCurrent(lease) }
        guard current() else { return .failure("Couldn’t connect to your account. Please try again.") }
        var before: Set<String>?
        let outcome = await questionCheckout.purchase(owner: uid, product: pack, isCurrent: current,
            balance: {
                guard await AccountState.shared.refresh() else { return nil }
                let snapshot = await self.questionSnapshot(product: pack)
                before = snapshot?.transactions
                return snapshot
            }, open: {
                do {
                    Telemetry.checkout(package.storeProduct, surface: .credits, completed: false, owner: uid)
                    let result = try await self.buy(package)
                    if result.userCancelled {
                        Telemetry.shared.record(.purchaseFailed(.credits, reason: .cancelled), owner: uid)
                        return .cancelled
                    }
                    Telemetry.checkout(package.storeProduct, surface: .credits, completed: true, owner: uid)
                    if current() { self.apply(result.customerInfo) }
                    return .paid
                } catch {
                    if let rc = error as? RevenueCat.ErrorCode, rc == .purchaseCancelledError {
                        Telemetry.shared.record(.purchaseFailed(.credits, reason: .cancelled), owner: uid)
                        return .cancelled
                    }
                    Telemetry.shared.record(.purchaseFailed(.credits, reason: .store), owner: uid)
                    Telemetry.shared.report(.purchase, .store, owner: uid)
                    // The App Store said no and recorded nothing for this pack: no charge, so the
                    // checkout is released. Anything ambiguous stays pending.
                    if let declined = Self.storeDeclined(error), let before,
                       let now = await self.storeTransactions(pack.rawValue), now.subtracting(before).isEmpty {
                        return .rejected(declined)
                    }
                    throw error
                }
            }, reconcile: {
                await self.reconcileQuestionSnapshot(product: pack, before: before)
            })
        if outcome == .delivered { Telemetry.shared.record(.unlocked(.credits), owner: uid) }
        return outcome
    }

    /// Safe to retry: /sync-purchases credits each store transaction only once.
    @discardableResult
    func checkPendingQuestions() async -> Bool {
        guard isConfigured, AuthService.shared.isSignedIn else { return false }
        let uid = AuthService.shared.accountKey
        let lease = ProfileStore.shared.lease
        loadPendingQuestion()
        let hadPending = questionCheckout.receipt(owner: uid) != nil
        let receipt = questionCheckout.receipt(owner: uid)
        let confirmed = await questionCheckout.check(owner: uid,
            isCurrent: { AuthService.shared.isSignedIn && ProfileStore.shared.isCurrent(lease) },
            reconcile: {
                if let receipt {
                    return await self.reconcileQuestionSnapshot(
                        product: receipt.product, before: receipt.legacyCompleted ? nil : receipt.previousTransactions
                    )
                }
                guard await AccountState.shared.syncPurchases() else { return nil }
                return AccountState.shared.walletQuestions.map { QuestionCheckout.Snapshot(balance: $0, transactions: []) }
            })
        if confirmed, hadPending { Telemetry.shared.record(.unlocked(.credits), owner: uid) }
        return confirmed
    }

    private func questionSnapshot(product: QuestionPack) async -> QuestionCheckout.Snapshot? {
        let lease = ProfileStore.shared.lease
        guard hasCurrentAccount, let info = try? await Purchases.shared.customerInfo(fetchPolicy: .fetchCurrent),
              hasCurrentAccount, ProfileStore.shared.isCurrent(lease), let balance = AccountState.shared.walletQuestions else { return nil }
        let transactions = Set(info.nonSubscriptions.filter { $0.productIdentifier == product.rawValue }.map(\.transactionIdentifier))
        return QuestionCheckout.Snapshot(balance: balance, transactions: transactions)
    }

    private func reconcileQuestionSnapshot(product: QuestionPack, before: Set<String>?) async -> QuestionCheckout.Snapshot? {
        let lease = ProfileStore.shared.lease
        guard let transactions = await storeTransactions(product.rawValue), ProfileStore.shared.isCurrent(lease) else { return nil }
        let candidates = before.map {
            transactions.subtracting($0).filter { !$0.isEmpty && $0.utf8.count <= 256 }.sorted().prefix(32)
        }
        let probe: [String: Any]? = if let candidates, !candidates.isEmpty {
            ["productId": product.rawValue, "transactionIds": Array(candidates)]
        } else { nil }
        guard let result = await AccountState.shared.reconcilePurchases(questionPurchase: probe),
              ProfileStore.shared.isCurrent(lease), let balance = AccountState.shared.walletQuestions else { return nil }
        return QuestionCheckout.Snapshot(balance: balance, transactions: transactions,
            purchaseConfirmed: result["questionPurchaseConfirmed"] as? Bool)
    }

    func purchase(_ package: Package, expected session: ProfileSessionLease, fromAsk: Bool = false, coupon: Coupons.Coupon? = nil) async -> Outcome {
        guard !AdminPreviewStore.shared.isActive else { return .failure("Turn off local preview mode before making a purchase.") }
        guard isConfigured else { return .failure("The store is unavailable. Please reopen Orbitara and try again.") }
        guard ProfileStore.shared.isCurrent(session), AuthService.shared.isSignedIn else {
            return .failure("Sign in before purchasing Pro.")
        }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard !Task.isCancelled, ProfileStore.shared.isCurrent(session),
              boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey else {
            return .failure("Couldn’t connect to your account. Please try again.")
        }
        guard !needsProActivation else { return .failure(Self.proActivationMessage) }
        guard !AccountState.shared.isPremium else { return .failure("Orbitara Pro is already active on your account.") }
        // A coupon is signed fresh at the tap. If the store will not sign it, nothing is charged.
        var offer: PromotionalOffer?
        if let coupon {
            guard package.storeProduct.productIdentifier == coupon.productId,
                  let discount = package.storeProduct.discounts.first(where: { Coupons.sameOffer($0.offerIdentifier, coupon.offerId) }),
                  let signed = try? await Purchases.shared.promotionalOffer(forProductDiscount: discount, product: package.storeProduct)
            else { return .failure("\(coupon.code) isn't available on your account right now. Remove it to continue at the full price.") }
            guard ProfileStore.shared.isCurrent(session), uid == AuthService.shared.accountKey else { return .cancelled }
            offer = signed
        }
        do {
            Telemetry.checkout(package.storeProduct, surface: .subscription, completed: false, owner: uid)
            let result = try await buy(package, offer: offer)
            if result.userCancelled { Telemetry.shared.record(.purchaseFailed(.subscription, reason: .cancelled), owner: uid); return .cancelled }
            guard ProfileStore.shared.isCurrent(session), boundUser == uid, Purchases.shared.appUserID == uid else {
                return .failure("Your account changed. Sign back in to check your purchase.")
            }
            Telemetry.checkout(package.storeProduct, surface: .subscription, completed: true, owner: uid)
            if let coupon, offer != nil { CouponStore.shared.log(.offerPurchase, coupon) }
            var askStart: ProductEvent.AskProStart?
            if fromAsk {
                let product = package.storeProduct
                let entitlement = result.customerInfo.entitlements.active.values.first { $0.productIdentifier == product.productIdentifier }
                switch entitlement?.periodType {
                case .trial: askStart = .trial
                case .normal, .prepaid: askStart = product.price > 0 ? .paid : .unclassified
                default: askStart = .unclassified
                }
            }
            pendingProPurchase = (uid, askStart)
            await AccountState.shared.syncPurchases()
            guard ProfileStore.shared.isCurrent(session) else { return .cancelled }
            guard confirmProActivation(for: uid) else { return .pending }
            apply(result.customerInfo)
            return .success
        } catch {
            if let rc = error as? RevenueCat.ErrorCode, rc == .purchaseCancelledError { Telemetry.shared.record(.purchaseFailed(.subscription, reason: .cancelled), owner: uid); return .cancelled }
            Telemetry.shared.record(.purchaseFailed(.subscription, reason: .store), owner: uid)
            Telemetry.shared.report(.purchase, .store, owner: uid)
            if let coupon, let rc = error as? RevenueCat.ErrorCode, rc == .ineligibleError || rc == .invalidPromotionalOfferError {
                return .failure("The App Store didn't accept \(coupon.code) for this Apple Account. Remove it to continue at the full price.")
            }
            return .failure("Couldn't confirm the purchase. Check your subscription in Settings or use Restore before trying again.")
        }
    }

    func checkProActivation(expected session: ProfileSessionLease) async -> Bool {
        guard ProfileStore.shared.isCurrent(session), AuthService.shared.isSignedIn, !checkoutInProgress else { return false }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        await AccountState.shared.syncPurchases()
        guard ProfileStore.shared.isCurrent(session) else { return false }
        return confirmProActivation(for: session.owner)
    }

    private func confirmProActivation(for uid: String) -> Bool {
        guard AccountState.shared.serverPremium else { return false }
        if let pending = pendingProPurchase, pending.owner == uid {
            pendingProPurchase = nil
            Telemetry.shared.record(.unlocked(.subscription), owner: uid)
            if let kind = pending.askStart { Telemetry.shared.record(.askProStarted(kind), owner: uid) }
        }
        return true
    }

    func managementURL(expected session: ProfileSessionLease) async -> URL? {
        guard isConfigured, ProfileStore.shared.isCurrent(session), AuthService.shared.isSignedIn else { return nil }
        await bind(uid: session.owner)
        guard !Task.isCancelled, ProfileStore.shared.isCurrent(session), hasCurrentAccount,
              let info = try? await Purchases.shared.customerInfo(),
              ProfileStore.shared.isCurrent(session), hasCurrentAccount,
              let url = info.managementURL, url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    func restore(expected session: ProfileSessionLease) async -> RestoreOutcome {
        guard isConfigured else { return .failure("The store is unavailable. Please reopen Orbitara and try again.") }
        guard ProfileStore.shared.isCurrent(session), AuthService.shared.isSignedIn else {
            return .failure("Sign in before restoring purchases.")
        }
        guard !checkoutInProgress else { return .failure("A checkout is already open.") }
        checkoutInProgress = true
        defer { checkoutInProgress = false }
        let uid = AuthService.shared.accountKey
        await bind(uid: uid)
        guard !Task.isCancelled, ProfileStore.shared.isCurrent(session),
              boundUser == uid, Purchases.shared.appUserID == uid, uid == AuthService.shared.accountKey else {
            return .failure("Couldn’t connect to your account. Please try again.")
        }
        do {
            let info = try await Purchases.shared.restorePurchases()
            guard ProfileStore.shared.isCurrent(session), boundUser == uid, Purchases.shared.appUserID == uid else {
                return .cancelled
            }
            apply(info)
            let synced = await AccountState.shared.syncPurchases()
            guard ProfileStore.shared.isCurrent(session) else { return .cancelled }
            let found = !info.entitlements.active.isEmpty || !info.activeSubscriptions.isEmpty || !info.nonSubscriptions.isEmpty
            Telemetry.shared.record(.restored(succeeded: found, entitlements: info.entitlements.active.count), owner: uid)
            guard found else { return .noPurchases }
            let active = confirmProActivation(for: uid)
            return .restored(isPro: active, syncing: !active && (!synced || needsProActivation))
        } catch {
            Telemetry.shared.record(.restored(succeeded: false, entitlements: 0), owner: uid)
            Telemetry.shared.report(.restore, .store, owner: uid)
            return .failure("We couldn't reach the App Store. Try again in a moment.")
        }
    }

    private func apply(_ info: CustomerInfo) {
        let active = info.entitlements.active
        // A subscription under some other entitlement name is still Pro: it always carries an
        // expiry, and the lifetime chart never does (Android: BillingManager.handleCustomerInfo).
        proEntitled = Self.proEntitlements.contains { active[$0] != nil } || active.values.contains { $0.expirationDate != nil }
        storeProRecorded = proEntitled || info.activeSubscriptions.contains { Self.planProducts[$0] != nil }
        natalEntitled = Self.natalEntitlements.contains { active[$0] != nil }
        if hasCurrentAccount { CouponStore.shared.noteProHistory(info) }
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
