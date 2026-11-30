import Foundation
import Observation

enum OfferKind: String, Codable, CaseIterable, Identifiable {
    case notifications = "NOTIFICATIONS", pro = "PRO", packs = "PACKS", birthChart = "BIRTH_CHART", compatibility = "COMPATIBILITY", invite = "INVITE"
    var id: String { rawValue }
    var isHomeInvitation: Bool { self == .notifications || self == .invite }
}
struct OfferCounter: Codable {
    var visits = 0; var nextAt = 2; var last: OfferKind?; var invitedAt: Int64 = 0
    var shownOn: String?; var otherAt: Int64 = 0; var invited = false
    private enum CodingKeys: String, CodingKey { case visits, nextAt, last, invitedAt, shownOn, otherAt, invited }
    init(visits: Int = 0, nextAt: Int = 2, last: OfferKind? = nil, invitedAt: Int64 = 0,
         shownOn: String? = nil, otherAt: Int64 = 0, invited: Bool = false) {
        self.visits = visits; self.nextAt = nextAt; self.last = last; self.invitedAt = invitedAt
        self.shownOn = shownOn; self.otherAt = otherAt; self.invited = invited
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        visits = try values.decodeIfPresent(Int.self, forKey: .visits) ?? 0
        nextAt = try values.decodeIfPresent(Int.self, forKey: .nextAt) ?? 2
        last = try values.decodeIfPresent(OfferKind.self, forKey: .last)
        invitedAt = try values.decodeIfPresent(Int64.self, forKey: .invitedAt) ?? 0
        shownOn = try values.decodeIfPresent(String.self, forKey: .shownOn)
        otherAt = try values.decodeIfPresent(Int64.self, forKey: .otherAt) ?? 0
        invited = try values.decodeIfPresent(Bool.self, forKey: .invited) ?? (invitedAt > 0)
    }
}
struct OfferHoldings: Codable {
    let notificationsOn: Bool; let isPro: Bool; let hasBirthChart: Bool; let hasCompatibilityReport: Bool
    var blocked: [OfferKind] = []

    static func homeInvitations(notificationsOn: Bool) -> Self {
        Self(notificationsOn: notificationsOn, isPro: false, hasBirthChart: false,
             hasCompatibilityReport: false, blocked: OfferKind.allCases.filter { !$0.isHomeInvitation })
    }
}
struct OfferPlan: Decodable { let state: OfferCounter; let offer: OfferKind? }
struct SharePromptCounter: Codable { var lastShown: Int64 = 0; var shows = 0; var dismissals = 0; var shared = false }

@MainActor protocol InvitationRules {
    func visit(_ state: OfferCounter, holdings: OfferHoldings, now: Int64, day: String) -> OfferPlan?
    func shown(_ state: OfferCounter, kind: OfferKind, gap: Int, now: Int64, day: String) -> OfferCounter?
    func invited(_ state: OfferCounter, now: Int64) -> OfferCounter?
    func claimShare(_ state: SharePromptCounter, now: Int64) -> SharePromptCounter?
}

/// Device-wide offer fatigue, matching Android. No account or purchase data is stored here.
@MainActor @Observable final class InvitationStore {
    private(set) var counter: OfferCounter
    private(set) var shareCounter: SharePromptCounter
    private var counted = false
    private let defaults: UserDefaults
    private let rules: any InvitationRules
    private let now: () -> Int64
    private let gap: () -> Int
    private let day: () -> String

    init(defaults: UserDefaults, rules: any InvitationRules, now: @escaping () -> Int64,
         gap: @escaping () -> Int = { Int.random(in: 3...5) },
         day: @escaping () -> String = { InvitationStore.localDay() }) {
        self.defaults = defaults; self.rules = rules; self.now = now; self.gap = gap; self.day = day
        counter = defaults.data(forKey: "orbitara.offers.state").flatMap { try? JSONDecoder().decode(OfferCounter.self, from: $0) } ?? OfferCounter()
        shareCounter = defaults.data(forKey: "orbitara.share.prompt").flatMap { try? JSONDecoder().decode(SharePromptCounter.self, from: $0) } ?? SharePromptCounter()
    }

    func beginVisit(holdings: OfferHoldings) -> OfferKind? {
        guard !counted else { return nil }
        counted = true
        guard let plan = rules.visit(counter, holdings: holdings, now: now(), day: day()) else { return nil }
        counter = plan.state; save()
        return plan.offer
    }
    func backgrounded() { counted = false }

    @discardableResult func markShown(_ kind: OfferKind) -> Bool {
        var share = shareCounter
        if kind == .invite {
            guard let updated = rules.claimShare(shareCounter, now: now()) else { return false }
            share = updated
        }
        guard let updated = rules.shown(counter, kind: kind, gap: gap(), now: now(), day: day()) else { return false }
        shareCounter = share; counter = updated; save(); return true
    }
    func dismissed(_ kind: OfferKind) {
        if kind == .invite { shareCounter.dismissals += 1; save() }
    }
    /// Shares the weekly/lifetime budget with Home's invite offer, without advancing visits.
    @discardableResult func claimHighPoint() -> Bool {
        guard let updated = rules.claimShare(shareCounter, now: now()) else { return false }
        shareCounter = updated; save(); return true
    }
    func accepted(_ kind: OfferKind) {
        if kind == .invite { counter = rules.invited(counter, now: now()) ?? counter; save() }
    }
    /// Opening a share composer suppresses future prompts; it doesn't prove a message was sent.
    func shareComposerOpened() {
        shareCounter.shared = true
        counter = rules.invited(counter, now: now()) ?? counter
        save()
    }
    private func save() {
        defaults.set(try? JSONEncoder().encode(counter), forKey: "orbitara.offers.state")
        defaults.set(try? JSONEncoder().encode(shareCounter), forKey: "orbitara.share.prompt")
    }
    nonisolated private static func localDay() -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
