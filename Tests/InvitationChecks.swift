import Foundation

@MainActor final class ReferralHarness {
    var uid = "reader-A"
    var real = true
    var registered = "AAAA2222"
    var claimed: [(String, String)] = []
    var responses: [ReferralClaimResult] = []
    var onClaim: (() -> Void)?
    var onRegister: (() -> Void)?
    var applied: [Data] = []
    var holdClaims = false
    var held: [CheckedContinuation<Void, Never>] = []
    func register(_ uid: String) async -> String? { onRegister?(); await Task.yield(); return registered }
    func claim(_ uid: String, _ code: String) async -> ReferralClaimResult {
        precondition(uid == self.uid && real)
        claimed.append((uid, code)); onClaim?()
        if holdClaims { await withCheckedContinuation { held.append($0) } }
        else { await Task.yield() }
        precondition(!responses.isEmpty); return responses.removeFirst()
    }
}
@MainActor final class RuleHarness: InvitationRules {
    var plans: [OfferPlan] = []
    var calls = 0
    var canShare = true
    var canShow = true
    func visit(_ state: OfferCounter, holdings: OfferHoldings, now: Int64, day: String) -> OfferPlan? { calls += 1; return plans.removeFirst() }
    func shown(_ state: OfferCounter, kind: OfferKind, gap: Int, now: Int64, day: String) -> OfferCounter? {
        guard canShow else { return nil }
        var result = state; result.nextAt = state.visits + gap; result.last = kind
        result.shownOn = day; result.otherAt = now; return result
    }
    func invited(_ state: OfferCounter, now: Int64) -> OfferCounter? { var result = state; result.invitedAt = now; result.invited = true; return result }
    func claimShare(_ state: SharePromptCounter, now: Int64) -> SharePromptCounter? {
        canShare ? .init(lastShown: now, shows: state.shows + 1, dismissals: state.dismissals, shared: state.shared) : nil
    }
}

@main enum InvitationChecks {
    static func expect(_ value: Bool, _ message: String = "Invitation check failed") { precondition(value, message) }
    @MainActor static func main() async throws {
        let suite = "orbitara.invite.check.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = try JSONDecoder().decode(OfferCounter.self, from: Data("{\"visits\":12,\"nextAt\":15,\"last\":\"PRO\",\"invitedAt\":123}".utf8))
        expect(legacy.visits == 12 && legacy.nextAt == 15 && legacy.last == .pro && legacy.invited)
        expect(legacy.shownOn == nil && legacy.otherAt == 0, "Old cadence data must migrate without resetting previous visits/invites")
        let fixturePath = CommandLine.arguments[1]
        let sharedCounters = try JSONDecoder().decode([OfferCounter].self, from: Data(contentsOf: URL(fileURLWithPath: fixturePath)))
        expect(sharedCounters.count == 3)
        expect(sharedCounters[0].shownOn == "2026-11-06" && sharedCounters[0].nextAt == 2 && sharedCounters[0].otherAt == 0)
        expect(sharedCounters[1].last == .pro && sharedCounters[1].nextAt == 15 && sharedCounters[1].otherAt == 1_790_000_000_000)
        expect(sharedCounters[2].invited && sharedCounters[2].invitedAt == 1_790_000_000_000)
        let h = ReferralHarness()
        func make() -> ReferralStore {
            ReferralStore(defaults: defaults, account: { h.uid }, signedIn: { h.real },
                normalize: { $0 == "invalid" ? nil : $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() },
                register: h.register, claim: h.claim, applyAccount: { h.applied.append($0) })
        }
        let account = Data("{\"questionsAvailable\":10,\"questions\":10}".utf8)
        let store = make()
        await store.loadCode(); expect(store.code == "AAAA2222")
        expect(!store.capture("invalid") && !store.capture("AAAA2222"))
        h.responses = [.retry, .applied(account: account, reward: 5)]
        expect(store.capture("FRND3333"))
        expect(!store.capture("OTHER444"), "Unfinished intent keeps its original code")
        h.onClaim = { expect(make().pendingCode == "FRND3333", "Intent is durable before HTTP") }
        await store.resumePending()
        expect(store.pendingCode == "FRND3333" && h.applied.isEmpty)
        let recovered = make()
        await recovered.resumePending()
        expect(recovered.pendingCode == nil && h.applied == [account])
        expect(h.claimed.map(\.1) == ["FRND3333", "FRND3333"])
        expect(!recovered.capture("NEXT5555"), "A confirmed account can't redeem twice")
        h.onClaim = nil

        h.uid = "reader-B"; store.reset()
        expect(store.code == nil && store.pendingCode == nil)
        h.responses = [.rejected("Not found"), .alreadyApplied(account: account)]
        await store.apply("BADCODE1")
        expect(store.pendingCode == nil && store.message == "Not found")
        await store.apply("GOODCODE")
        expect(h.applied.count == 2 && !store.capture("ANOTHER1"))

        // A signed-out link binds once to the account that signs in, not to another account.
        h.uid = "anonymous"; h.real = false; store.reset()
        expect(store.capture("FIRST123")); expect(store.capture("SECOND12"))
        await store.resumePending()
        let count = h.claimed.count
        h.uid = "reader-C"; h.real = true; store.reset()
        expect(store.pendingCode == "FIRST123" && !store.capture("NEWER123"), "A captured invite binds before a later manual code can replace it")
        h.responses = [.retry]
        await store.resumePending()
        expect(h.claimed.count == count + 1 && h.claimed.last?.1 == "FIRST123")
        h.uid = "reader-D"
        expect(store.incomingCode == nil && !store.isForCurrentAccount)
        store.reset()
        expect(store.pendingCode == nil)
        await store.resumePending(); expect(h.claimed.count == count + 1)
        h.uid = "reader-C"; store.reset(); expect(store.pendingCode == "FIRST123")

        // Results after an account switch cannot change a new wallet/code cache.
        h.responses = [.applied(account: account, reward: 5)]
        let applications = h.applied.count
        h.onClaim = { h.uid = "reader-D"; store.reset() }
        await store.resumePending()
        expect(h.applied.count == applications && store.pendingCode == nil)
        h.onClaim = nil
        h.onRegister = { h.uid = "reader-E"; store.reset() }
        await store.loadCode()
        expect(store.code == nil && make().code == nil)
        h.onRegister = nil

        // Duplicate taps are ignored while the same request is suspended.
        h.uid = "reader-F"; store.reset(); h.responses = [.retry]; h.holdClaims = true
        let task = Task { await store.apply("FRIEND12") }
        for _ in 0..<1000 { if h.held.count == 1 { break }; await Task.yield() }
        let beforeDuplicate = h.claimed.count
        await store.apply("FRIEND12")
        h.held.removeFirst().resume()
        await task.value
        expect(h.claimed.count == beforeDuplicate)
        h.uid = "reader-cancel"; store.reset(); h.responses = [.applied(account: account, reward: 5)]
        let appliedBeforeCancel = h.applied.count
        let cancel = Task { await store.apply("FRIEND12") }
        for _ in 0..<1000 { if h.held.count == 1 { break }; await Task.yield() }
        cancel.cancel(); h.held.removeFirst().resume(); await cancel.value
        expect(h.applied.count == appliedBeforeCancel && store.pendingCode == "FRIEND12" && !store.isWorking)
        h.holdClaims = false
        store.signedOut(); h.uid = "reader-G"; store.reset()
        expect(store.code == nil && store.pendingCode == nil)

        // Logout preserves a reader's retry intent; deletion removes only that UID's metadata.
        h.uid = "delete-pending"; store.reset()
        expect(store.capture("FRIEND12")); await store.loadCode()
        store.signedOut()
        expect(make().pendingCode == "FRIEND12")
        h.uid = "keep-pending"; store.reset(); expect(store.capture("OTHER123"))
        store.clearAccount(uid: "delete-pending")
        expect(store.pendingCode == "OTHER123" && make().pendingCode == "OTHER123")
        h.uid = "delete-pending"
        expect(make().pendingCode == nil && make().code == nil)
        h.uid = "reader-A"; store.reset()
        expect(!store.capture("OTHER123"), "The earlier confirmed-use flag still exists")
        store.clearAccount(uid: "reader-A")
        expect(store.pendingCode == nil && store.code == nil && make().capture("OTHER123"), "Deletion removes confirmed-use metadata too")

        h.uid = "delete-in-flight"; store.reset(); h.holdClaims = true
        h.responses = [.applied(account: account, reward: 5)]
        let beforeDeletedClaim = h.applied.count
        let deletingClaim = Task { await store.apply("FRIEND12") }
        for _ in 0..<1000 { if h.held.count == 1 { break }; await Task.yield() }
        expect(h.held.count == 1)
        store.clearAccount(uid: h.uid)
        h.held.removeFirst().resume(); await deletingClaim.value
        expect(h.applied.count == beforeDeletedClaim && make().pendingCode == nil && make().capture("OTHER123"),
               "A claim finishing after deletion cannot apply a wallet or recreate used/pending metadata")
        h.holdClaims = false

        func response(_ status: Int, _ value: [String: Any]) -> ReferralClaimResult {
            ReferralResponse.parse(status: status, data: try! JSONSerialization.data(withJSONObject: value))
        }
        if case .applied(_, let reward) = response(200, ["success": true, "rewardQuestions": 5, "account": ["questions": 10]]) { expect(reward == 5) }
        else { preconditionFailure("Valid grant rejected") }
        for value in [[:], ["success": true], ["success": true, "rewardQuestions": 5, "account": [:]]] as [[String: Any]] {
            if case .retry = response(200, value) {} else { preconditionFailure("Unconfirmed grant accepted") }
        }
        for status in [401, 429, 503] { if case .retry = response(status, [:]) {} else { preconditionFailure("Retry lost") } }
        if case .rejected = response(409, ["code": "not_new_account"]) {} else { preconditionFailure("Old-account rejection lost") }
        if case .alreadyApplied = response(409, ["account": ["questions": 10]]) {} else { preconditionFailure("Server reconciliation lost") }

        let rules = RuleHarness()
        rules.plans = [.init(state: .init(visits: 1), offer: nil), .init(state: .init(visits: 2), offer: .invite)]
        let offers = InvitationStore(defaults: defaults, rules: rules, now: { 99_999_999_999 }, gap: { 3 })
        let holdings = OfferHoldings(notificationsOn: false, isPro: false, hasBirthChart: false, hasCompatibilityReport: false)
        let home = OfferHoldings.homeInvitations(notificationsOn: false)
        expect(Set(home.blocked) == Set([.pro, .packs, .birthChart, .compatibility]))
        expect(OfferKind.allCases.filter(\.isHomeInvitation) == [.notifications, .invite])
        expect(offers.beginVisit(holdings: holdings) == nil)
        expect(offers.beginVisit(holdings: holdings) == nil && rules.calls == 1)
        offers.backgrounded(); expect(offers.beginVisit(holdings: holdings) == .invite)
        rules.canShare = false; expect(!offers.markShown(.invite) && offers.shareCounter.shows == 0)
        rules.canShare = true; rules.canShow = false
        expect(!offers.markShown(.invite) && offers.shareCounter.shows == 0, "A failed presentation cannot consume fatigue")
        rules.canShow = true; expect(offers.markShown(.invite))
        expect(offers.counter.nextAt == 5 && offers.shareCounter.shows == 1)
        offers.dismissed(.invite); offers.dismissed(.pro)
        expect(offers.shareCounter.dismissals == 1)
        offers.accepted(.invite)
        expect(offers.counter.invitedAt == 99_999_999_999 && !offers.shareCounter.shared, "Accepting the offer rests invites without claiming a share was sent")
        offers.shareComposerOpened()
        let reopened = InvitationStore(defaults: defaults, rules: rules, now: { 99_999_999_999 })
        expect(reopened.shareCounter.shared && reopened.counter.invitedAt == 99_999_999_999 && reopened.counter.invited)
        expect(reopened.counter.shownOn != nil && reopened.counter.otherAt == 99_999_999_999)
        defaults.removeObject(forKey: "orbitara.share.prompt")
        let moments = InvitationStore(defaults: defaults, rules: rules, now: { 99_999_999_999 })
        let visitsBeforeMoment = moments.counter.visits
        expect(moments.claimHighPoint() && moments.counter.visits == visitsBeforeMoment && moments.shareCounter.shows == 1)
        rules.canShare = false
        expect(!moments.claimHighPoint(), "Home and completed-reading moments must use the same fatigue gate")

        let text = InvitePayload.text(audience: .friend, code: "FRND3333", listing: "https://apps.apple.com/app/orbitara/id123456789")
        expect(text.contains("FRND3333") && text.contains("orbitara://invite?ref=FRND3333") && text.contains("Get Orbitara:"))
        let androidLine = text.components(separatedBy: "\n").first { $0.hasPrefix("Other phones: ") }!
        let androidURL = URL(string: String(androidLine.dropFirst("Other phones: ".count)))!
        let androidQuery = URLComponents(url: androidURL, resolvingAgainstBaseURL: false)!.queryItems!
        expect(androidQuery.first { $0.name == "id" }?.value == "com.orbitara.astrology")
        let referrer = androidQuery.first { $0.name == "referrer" }!.value!
        let inner = URLComponents(string: "orbitara://install?" + referrer)!.queryItems!
        expect(inner.first { $0.name == "ref" }?.value == "FRND3333" && inner.count == 4)
        for bad in ["https://apps.apple.com.evil.invalid/app/id123", "http://apps.apple.com/app/id123", "https://user:pass@apps.apple.com/app/id123", "https://apps.apple.com/app/idYOUR_APP_ID"] {
            expect(!InvitePayload.text(audience: .partner, code: "FRND3333", listing: bad).contains("Get Orbitara:"))
        }
        print("Invitation checks passed: durable referral retries, server-only balances, invalid codes, account isolation, stale results, duplicate taps, response validation, offer persistence/fatigue and share payloads.")
    }
}
