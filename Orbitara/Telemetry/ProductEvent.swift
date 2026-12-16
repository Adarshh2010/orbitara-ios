import Foundation

/// Only categorical values, validated service identifiers and bounded counts reach reporting.
nonisolated enum TelemetryValue: Codable, Equatable, Sendable {
    case text(String), integer(Int), number(Double), flag(Bool)
    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let flag = try? value.decode(Bool.self) { self = .flag(flag) }
        else if let integer = try? value.decode(Int.self) { self = .integer(integer) }
        else if let number = try? value.decode(Double.self), number.isFinite { self = .number(number) }
        else { self = .text(try value.decode(String.self)) }
    }
    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self { case .text(let x): try value.encode(x); case .integer(let x): try value.encode(x)
        case .number(let x): try value.encode(x); case .flag(let x): try value.encode(x) }
    }
    var value: Any { switch self { case .text(let x): x; case .integer(let x): x; case .number(let x): x; case .flag(let x): x } }
}

nonisolated enum TelemetryScreen: String, CaseIterable { case home, ask, journal, explore, profile, onboarding, chart, compatibility, tarot, palm, orba, sound, reports, chartStudio, readingHistory, streak, invite, privacy }
nonisolated enum TelemetryFeature: String, CaseIterable { case dailyCard = "daily_card", chart = "chart_viewed", tarot, compatibility, journal, palmistry, moon, orba, sound, skyLive = "sky_live", askDeepReading = "ask_read_deeper" }
nonisolated enum TelemetryReading: String, CaseIterable { case ask, chart, match }
nonisolated enum TelemetryProvider: String, CaseIterable { case email, google, apple }
nonisolated enum TelemetrySurface: String, CaseIterable {
    case subscription, natal = "natal_chart", compatibility = "compatibility_report", year2027 = "year_forecast_2027", credits = "credit_pack", partner = "partner_change"
    var placement: String { switch self { case .subscription: "pro"; case .natal: "natal"; case .compatibility: "compatibility"; case .year2027: "forecast2027"; case .credits: "ask"; case .partner: "partner_change" } }
}
nonisolated enum TelemetryTrigger: String, CaseIterable { case general, profile, askLimit = "ask_limit", deepReading = "deep_reading", tarot, intimacy, palm, chart, compatibility, year2027, credits, partner, other }
nonisolated enum TelemetryFailure: String, CaseIterable { case network, server, unavailable, cancelled, accountChanged = "account_changed", invalidResponse = "invalid_response", store }
nonisolated enum TelemetryOperation: String, CaseIterable { case backend, purchase, restore, chart, palm, report, journal, configuration, liveActivity = "live_activity" }
nonisolated enum TelemetryNotificationKind: String, CaseIterable, Sendable { case received, opened }
nonisolated enum TelemetryNotificationSource: String, CaseIterable, Sendable { case local, remote }
nonisolated enum TelemetryReminderSlot: String, CaseIterable, Sendable { case morning, night }
nonisolated enum TelemetryNotificationSlot: String, CaseIterable, Sendable { case morning, night, campaign, unknown }

/// Control Center creates campaign identifiers with newId("cmp"): cmp_ and 12 lowercase letters.
/// Do not accept arbitrary payload text, legacy free-form identifiers or campaign titles.
nonisolated struct TelemetryCampaignID: Equatable, Sendable {
    let value: String
    init?(_ value: String) {
        guard value.count == 16, value.hasPrefix("cmp_"),
              value.dropFirst(4).allSatisfy({ $0.isASCII && $0 >= "a" && $0 <= "z" }) else { return nil }
        self.value = value
    }
}
nonisolated enum TelemetryEndpoint: String, CaseIterable {
    case ask, account = "account-state", purchaseSync = "sync-purchases", config = "app-config", palm = "palmistry", report = "report-writing"
    case partner, referral = "referral/claim", streakCheck = "streak/checkin", streakClaim = "streak/claim", streakRestore = "streak/restore"
    var operation: TelemetryOperation {
        switch self { case .purchaseSync: .purchase; case .config: .configuration; case .palm: .palm; case .report: .report; default: .backend }
    }
}

nonisolated struct ProductEvent: Equatable, Sendable {
    let name: String
    let parameters: [String: TelemetryValue]
    let ops: OpsEvent?
    private init(_ name: String, _ parameters: [String: TelemetryValue] = [:], ops: OpsEvent? = nil) {
        self.name = name; self.parameters = parameters; self.ops = ops
    }
    static func screen(_ screen: TelemetryScreen) -> Self { Self("screen_view", ["screen_name": .text(screen.rawValue), "screen_class": .text("Orbitara")]) }
    static func authentication(_ provider: TelemetryProvider, signup: Bool) -> Self {
        Self(signup ? "sign_up" : "login", ["method": .text(provider.rawValue)], ops: signup ? OpsEvent(.signup) : nil)
    }
    static var birthProfile: Self { Self("birth_profile", ops: OpsEvent(.birthProfile)) }
    static func feature(_ feature: TelemetryFeature) -> Self {
        let name = OpsEvent.Name(rawValue: feature.rawValue) ?? .featureUsed
        return Self("feature_used", ["feature_name": .text(feature.rawValue)], ops: OpsEvent(name, name == .featureUsed ? ["feature": .text(feature.rawValue)] : [:]))
    }
    static func reading(_ kind: TelemetryReading, completed: Bool) -> Self {
        let fields: [String: TelemetryValue] = ["reading_kind": .text(kind.rawValue)]
        return Self(completed ? "reading_completed" : "reading_started", fields, ops: OpsEvent(completed ? .readingCompleted : .readingStarted, fields))
    }
    static func question(category: String, length: Int) -> Self {
        // Existing Ask categories are authored labels. Unknown caller input is never forwarded.
        let label = ["General", "Love", "Career", "Money", "Health", "Family", "Growth", "Timing"].first { $0 == category } ?? "General"
        return Self("question_asked", ["category": .text(label), "question_length": .integer(max(0, min(10000, length)))], ops: OpsEvent(.ask))
    }
    static func answer(milliseconds: Int, followUp: Bool) -> Self {
        Self("answer_received", ["response_time_ms": .integer(max(0, min(600000, milliseconds)))],
             ops: OpsEvent(followUp ? .askFollowUpAnswered : .askAnswered))
    }
    enum AskProStart: CaseIterable { case trial, paid, unclassified }
    static func askProStarted(_ kind: AskProStart) -> Self {
        let step: OpsEvent.Name = switch kind {
        case .trial: .askProTrialStarted
        case .paid: .askProPaidStarted
        case .unclassified: .askProActivated
        }
        return Self(step.rawValue, ops: OpsEvent(step))
    }
    static func journalSaved(created: Bool) -> Self { Self(created ? "journal_entry_created" : "journal_entry_updated", ops: OpsEvent(.journal)) }
    static func notification(_ kind: TelemetryNotificationKind, source: TelemetryNotificationSource,
                             slot: TelemetryNotificationSlot, campaign: TelemetryCampaignID? = nil) -> Self {
        let fields: [String: TelemetryValue] = ["source": .text(source.rawValue), "slot": .text(slot.rawValue)]
        var opsFields = fields
        if source == .remote, let campaign { opsFields["campaignId"] = .text(campaign.value) }
        return Self("notification_" + kind.rawValue, fields,
                    ops: OpsEvent(kind == .received ? .notificationReceived : .notificationOpened, opsFields))
    }
    static func notificationSlotToggled(_ slot: TelemetryReminderSlot, enabled: Bool) -> Self {
        Self("notification_slot_toggled", ["slot": .text(slot.rawValue), "enabled": .integer(enabled ? 1 : 0)])
    }
    static func paywall(_ surface: TelemetrySurface, trigger: TelemetryTrigger, entitled: Bool) -> Self {
        Self("paywall_viewed", ["surface": .text(surface.rawValue), "trigger": .text(trigger.rawValue), "is_entitled": .integer(entitled ? 1 : 0)], ops: OpsEvent(.paywallViewed, ["placement": .text(surface.placement)]))
    }
    static func dismissed(_ surface: TelemetrySurface, trigger: TelemetryTrigger, seconds: Int) -> Self {
        let fields: [String: TelemetryValue] = ["surface": .text(surface.rawValue), "trigger": .text(trigger.rawValue), "seconds_on_screen": .integer(max(0, min(86400, seconds)))]
        return Self("paywall_dismissed", fields, ops: OpsEvent(.paywallDismissed, ["placement": .text(surface.placement)]))
    }
    static func checkout(_ surface: TelemetrySurface, product: String, amount: Double?, currency: String?) -> Self? {
        guard safeProduct(product) else { return nil }
        var fields: [String: TelemetryValue] = ["item_id": .text(product), "surface": .text(surface.rawValue)]
        addPrice(amount, currency, to: &fields)
        return Self("begin_checkout", fields, ops: OpsEvent(.checkoutStarted, ["productId": .text(product), "placement": .text(surface.placement)]))
    }
    static func purchased(_ surface: TelemetrySurface, product: String, amount: Double?, currency: String?) -> Self? {
        guard safeProduct(product) else { return nil }
        // StoreKit's automatically collected in_app_purchase remains the revenue source. This
        // custom callback measures the funnel without double-booking a Firebase purchase.
        var fields: [String: TelemetryValue] = ["item_id": .text(product), "surface": .text(surface.rawValue)]
        addPrice(amount, currency, to: &fields)
        return Self("store_purchase_completed", fields, ops: OpsEvent(.purchase, ["productId": .text(product), "placement": .text(surface.placement)]))
    }
    static func purchaseFailed(_ surface: TelemetrySurface, reason: TelemetryFailure) -> Self {
        Self(reason == .cancelled ? "checkout_cancelled" : "purchase_failed", ["surface": .text(surface.rawValue), "reason": .text(reason.rawValue)], ops: OpsEvent(reason == .cancelled ? .checkoutCancelled : .purchaseFailed, ["placement": .text(surface.placement)]))
    }
    static func unlocked(_ surface: TelemetrySurface) -> Self { Self("unlock_confirmed", ["surface": .text(surface.rawValue)]) }
    static func restored(succeeded: Bool, entitlements: Int) -> Self {
        Self("restore_purchases", ["succeeded": .flag(succeeded), "entitlements_found": .integer(max(0, min(10, entitlements)))], ops: OpsEvent(.restorePurchases))
    }
    /// Coupon events, named as on Android (AnalyticsManager.logOffer): offer_shown, offer_applied,
    /// offer_purchase and offer_entry_tapped, with the coupon's own catalogue values only.
    enum OfferEvent: String, CaseIterable { case offerShown = "offer_shown", offerApplied = "offer_applied", offerPurchase = "offer_purchase", offerEntryTapped = "offer_entry_tapped" }
    static let offerSources: Set<String> = ["today", "ask_out_of_credits", "ask_premium_required", "profile"]
    /// The coupon catalogue's own values (Coupons.catalogue), so nothing else reaches reporting.
    static let offerIds: Set<String> = ["annual-15off", "annual-10off", "annual-5off", "monthly-10off"]
    static let offerCodes: Set<String> = ["NEW15", "FIRST10", "COMEBACK10", "MONTH10", "ORB5"]
    static func offer(_ kind: OfferEvent, offerId: String, productId: String, code: String, source: String? = nil) -> Self {
        var fields: [String: TelemetryValue] = [:]
        if offerIds.contains(offerId) { fields["offer_id"] = .text(offerId) }
        if safeProduct(productId) { fields["product_id"] = .text(productId) }
        if offerCodes.contains(code) { fields["coupon_code"] = .text(code) }
        if let source, offerSources.contains(source) { fields["source"] = .text(source) }
        return Self(kind.rawValue, fields)
    }
    static func backend(_ endpoint: TelemetryEndpoint, status: Int, milliseconds: Int) -> Self {
        Self("backend_api_call", ["endpoint": .text(endpoint.rawValue), "status_code": .integer(max(-1, min(599, status))), "duration_ms": .integer(max(0, min(600000, milliseconds)))])
    }
    private static func safeProduct(_ value: String) -> Bool {
        value.hasPrefix("orbitara_") && value.count <= 80 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "." || $0 == "-") }
    }
    private static func addPrice(_ amount: Double?, _ currency: String?, to fields: inout [String: TelemetryValue]) {
        guard let amount, amount.isFinite, amount >= 0, let currency, currency.count == 3,
              currency.allSatisfy({ $0.isASCII && $0.isUppercase }) else { return }
        fields["value"] = .number(amount); fields["currency"] = .text(currency)
    }
}

nonisolated struct PaywallVisit: Sendable {
    let owner: String
    let surface: TelemetrySurface
    let trigger: TelemetryTrigger
    let started: Date
    private(set) var ended = false
    mutating func close(owner: String, converted: Bool, now: Date) -> ProductEvent? {
        guard !ended else { return nil }; ended = true
        guard owner == self.owner, !converted else { return nil }
        return .dismissed(surface, trigger: trigger, seconds: Int(max(0, min(86400, now.timeIntervalSince(started)))))
    }
}

/// Only the backend's supported names and categorical property values are persisted.
nonisolated struct OpsEvent: Codable, Equatable, Sendable {
    enum Name: String, Codable, CaseIterable, Sendable {
        case firstOpen = "first_open", sessionStart = "session_start", signup, birthProfile = "birth_profile", firstInsight = "first_insight", ask
        case askAnswered = "ask_answered", askFollowUpAnswered = "ask_followup_answered"
        case askProActivated = "ask_pro_activated", askProTrialStarted = "ask_pro_trial_started", askProPaidStarted = "ask_pro_paid_started"
        case dailyCard = "daily_card", chart = "chart_viewed", tarot, compatibility, journal, palmistry, featureUsed = "feature_used"
        case paywallViewed = "paywall_viewed", paywallDismissed = "paywall_dismissed", checkoutStarted = "checkout_started", checkoutCancelled = "checkout_cancelled", purchase, purchaseFailed = "purchase_failed", restorePurchases = "restore_purchases"
        case readingStarted = "reading_started", readingCompleted = "reading_completed"
        case notificationReceived = "notification_received", notificationOpened = "notification_opened"
    }
    let name: Name
    let props: [String: TelemetryValue]
    init(_ name: Name, _ props: [String: TelemetryValue] = [:]) { self.name = name; self.props = props.filter { Self.allowed($0.key, $0.value) } }
    private enum CodingKeys: CodingKey { case name, props }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try values.decode(Name.self, forKey: .name), try values.decode([String: TelemetryValue].self, forKey: .props))
    }
    private static func allowed(_ key: String, _ value: TelemetryValue) -> Bool {
        guard case .text(let text) = value else { return false }
        switch key {
        case "placement": return TelemetrySurface.allCases.contains { $0.placement == text }
        case "productId": return text.hasPrefix("orbitara_") && text.count <= 80 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) }
        case "feature": return TelemetryFeature.allCases.contains { $0.rawValue == text }
        case "reading_kind": return TelemetryReading.allCases.contains { $0.rawValue == text }
        case "slot": return TelemetryNotificationSlot(rawValue: text) != nil
        case "source": return TelemetryNotificationSource(rawValue: text) != nil
        case "campaignId": return TelemetryCampaignID(text) != nil
        default: return false
        }
    }
}
