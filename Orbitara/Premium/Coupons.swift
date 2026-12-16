import FirebaseAuth
import Foundation
import Observation
import RevenueCat

/// A coupon as the checkout shows it: its code, what it takes off in the store's own prices, and
/// either that it applies now (with its real deadline, if it has one) or why it does not.
struct ProCoupon: Identifiable, Equatable {
    let coupon: Coupons.Coupon
    let packageType: PackageType
    let saving: String?
    let eligible: Bool
    let reason: String?
    let endsAt: Date?
    var id: String { coupon.code }
    var code: String { coupon.code }
}

/// Which coupons the App Store offers this account, found when the plans load, and whether the
/// account has had Pro before (from its purchase history, Play included through RevenueCat).
@MainActor @Observable
final class CouponStore {
    static let shared = CouponStore()

    /// Code to the store's promotional offer for it, for coupons the store returned here.
    private(set) var offers: [String: StoreProductDiscount] = [:]
    private(set) var hadProAccounts: Set<String> = []
    private var owner: String?

    var offeredCodes: Set<String> { owner == AuthService.shared.accountKey ? Set(offers.keys) : [] }

    var hadPro: Bool {
        let key = AuthService.shared.accountKey
        return hadProAccounts.contains(key) || UserDefaults.standard.bool(forKey: Self.hadProKey(key))
    }

    /// When the signed-in account was made, from Firebase.
    var createdAt: Date? {
        guard AuthService.shared.isSignedIn else { return nil }
        return AuthService.shared.user?.metadata.creationDate
    }

    var entry: EntryCoupon? {
        EntryCoupon.pick(offered: offeredCodes, createdAt: createdAt, hadPro: hadPro, premium: AccountPresentation.shared.isPremium)
    }

    private static func hadProKey(_ account: String) -> String { "orbitara.coupons.hadPro." + account }

    /// Recorded from the store's purchase history; once true it stays true.
    func noteProHistory(_ info: CustomerInfo) {
        let pro: Set<String> = [Coupons.annualProduct, Coupons.monthlyProduct, "orbitara_pro_weekly"]
        let had = info.allPurchasedProductIdentifiers.contains { id in
            pro.contains(String(id.split(separator: ":").first ?? ""))
        }
        guard had else { return }
        let key = AuthService.shared.accountKey
        hadProAccounts.insert(key)
        UserDefaults.standard.set(true, forKey: Self.hadProKey(key))
    }

    /// Asks the store which promotional offers this account can buy on, and keeps the ones that
    /// belong to a coupon (and, for the deeper ones, only in the top price storefronts).
    func refresh(annual: StoreProduct?, monthly: StoreProduct?) async {
        let account = AuthService.shared.accountKey
        guard AuthService.shared.isSignedIn else { offers = [:]; owner = nil; return }
        let storefront = Purchases.isConfigured ? Purchases.shared.storeFrontCountryCode : nil
        var found: [String: StoreProductDiscount] = [:]
        for product in [annual, monthly].compactMap({ $0 }) where !product.discounts.isEmpty {
            let signable = await Purchases.shared.eligiblePromotionalOffers(forProduct: product)
            for coupon in Coupons.catalogue where coupon.productId == product.productIdentifier {
                if coupon.topTierOnly && !(storefront.map(Coupons.topTierStorefronts.contains) ?? false) { continue }
                if let offer = signable.first(where: { Coupons.sameOffer($0.discount.offerIdentifier, coupon.offerId) }),
                   offer.discount.price > 0 {
                    found[coupon.code] = offer.discount
                }
            }
        }
        guard account == AuthService.shared.accountKey else { return }
        offers = found
        owner = account
        await CouponNotice.arm(offered: found["NEW15"] != nil, createdAt: createdAt, premium: AccountPresentation.shared.isPremium)
    }

    func clear() {
        offers = [:]
        owner = nil
    }

    /// A tap on a Pro entry carrying a live coupon is logged with where it came from. Pro opens
    /// with nothing applied: the reader applies the coupon themself (owner, 16 Dec 2026).
    func noteTap(_ coupon: EntryCoupon?, source: String) {
        guard let coupon, coupon.live(at: .now), let c = Coupons.byCode(coupon.code) else { return }
        log(.offerEntryTapped, c, source: source)
    }

    func log(_ kind: ProductEvent.OfferEvent, _ coupon: Coupons.Coupon, source: String? = nil) {
        Telemetry.shared.record(.offer(kind, offerId: coupon.offerId, productId: coupon.productId, code: coupon.code, source: source),
                                owner: AuthService.shared.accountKey)
    }
}
