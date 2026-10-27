import Foundation
import Observation

enum OfferKind: String, Codable, CaseIterable, Identifiable {
    case notifications = "NOTIFICATIONS", pro = "PRO", packs = "PACKS", birthChart = "BIRTH_CHART", compatibility = "COMPATIBILITY", invite = "INVITE"
    var id: String { rawValue }
}
struct OfferCounter: Codable { var visits = 0; var nextAt = 2; var last: OfferKind?; var invitedAt: Int64 = 0 }
struct OfferHoldings: Codable {
    let notificationsOn: Bool; let isPro: Bool; let hasBirthChart: Bool; let hasCompatibilityReport: Bool
    var blocked: [OfferKind] = []
}
struct OfferPlan: Decodable { let state: OfferCounter; let offer: OfferKind? }
struct SharePromptCounter: Codable { var lastShown: Int64 = 0; var shows = 0; var dismissals = 0; var shared = false }

@MainActor protocol InvitationRules {
    func visit(_ state: OfferCounter, holdings: OfferHoldings, now: Int64) -> OfferPlan?
    func shown(_ state: OfferCounter, kind: OfferKind, gap: Int) -> OfferCounter?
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

    init(defaults: UserDefaults, rules: any InvitationRules, now: @escaping () -> Int64,
         gap: @escaping () -> Int = { Int.random(in: 2...4) }) {
        self.defaults = defaults; self.rules = rules; self.now = now; self.gap = gap
        counter = defaults.data(forKey: "orbitara.offers.state").flatMap { try? JSONDecoder().decode(OfferCounter.self, from: $0) } ?? OfferCounter()
        shareCounter = defaults.data(forKey: "orbitara.share.prompt").flatMap { try? JSONDecoder().decode(SharePromptCounter.self, from: $0) } ?? SharePromptCounter()
    }

    func beginVisit(holdings: OfferHoldings) -> OfferKind? {
        guard !counted else { return nil }
        counted = true
        guard let plan = rules.visit(counter, holdings: holdings, now: now()) else { return nil }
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
        guard let updated = rules.shown(counter, kind: kind, gap: gap()) else { return false }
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
}
