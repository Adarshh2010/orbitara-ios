import Foundation

@MainActor private final class RegistrationHarness {
    var owner: String? = "reader-A"
    var permission = true
    var token: String? = "device-token"
    var permissionCalls = 0, tokenCalls = 0
    var onPermission: (() -> Void)?
    var onToken: (() -> Void)?
    var paused: [Int: CheckedContinuation<String?, Never>] = [:]
    var pausesToken = false
    var writes: [(String, String)] = []
    func make() -> PushRegistrationStore {
        PushRegistrationStore(owner: { self.owner }, permission: {
            self.permissionCalls += 1; self.onPermission?(); return self.permission
        }, token: {
            let index = self.tokenCalls; self.tokenCalls += 1; self.onToken?()
            if self.pausesToken { return await withCheckedContinuation { self.paused[index] = $0 } }
            return self.token
        }, upload: { self.writes.append(($0, $1)) })
    }
    func waitFor(_ count: Int) async {
        for _ in 0..<1000 { if tokenCalls >= count { return }; await Task.yield() }
        preconditionFailure("Token lookup did not start")
    }
}

enum DebugLaunch { static let tab: String? = nil }
enum MainTabView { enum Destination { case home, ask, journal, explore, profile } }
@MainActor final class ReferralStore {
    static let shared = ReferralStore()
    func capture(_ code: String) {}
}

private struct CampaignFixture: Decodable { let key: String; let deepLink: String }

@main enum PushChecks {
    @MainActor static func main() async {
        func payload(_ data: [AnyHashable: Any], id: String = "remote") -> AppLink {
            PushPayload(userInfo: data, requestIdentifier: id).destination
        }
        for key in ["auto_ask_question", "extra_auto_ask_question", "question"] {
            precondition(payload([key: "  A thoughtful question? \n"]) == .ask("A thoughtful question?"))
        }
        precondition(payload(["auto_ask_question": "  ", "question": "Fallback?"]) == .ask("Fallback?"))
        precondition(payload(["question": String(repeating: "x", count: 7000)]) == .ask(String(repeating: "x", count: 6000)))
        precondition(payload(["question": 123]) == .home)
        precondition(payload(["question": "Draft first", "deepLink": "orbitara://palm"]) == .ask("Draft first"))
        for key in ["deepLink", "deep_link"] {
            precondition(payload([key: "orbitara://moon"]) == .moon)
            precondition(payload([key: "orbitara://tarot"]) == .tarot)
            precondition(payload([key: "orbitara://sky-event?id=full_2026-10-26"]) == .skyEvent("full_2026-10-26"))
            precondition(payload([key: "orbitara://ask?question=Filled%20only"]) == .ask("Filled only"))
        }
        for invalid in ["https://example.invalid/", "javascript:alert(1)", "orbitara://delete-account", "orbitara://palm/not-a-route", "orbitara://sky-event?id=x%2Fy", String(repeating: "x", count: 301)] {
            precondition(payload(["deep_link": invalid]) == .home)
        }
        precondition(payload([:], id: "orbitara.daily.night.2026-10-30") == .journal)
        precondition(payload([:], id: "orbitara.daily.morning.2026-10-30") == .home)
        precondition(payload(["deep_link": "orbitara://ask?q=An%20Android%20draft"]) == .ask("An Android draft"))
        precondition(payload(["deep_link": "orbitara://ask?prefill=One%20more"]) == .ask("One more"))
        let campaigns = try! JSONDecoder().decode([CampaignFixture].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let targets: [String: AppLink] = ["morning": .home, "evening": .home, "relationship": .compatibility, "ask": .ask(nil),
            "tarot": .tarot, "daily_card": .tarot, "compatibility": .compatibility, "forecast2027": .year2027,
            "purchase": .home, "reengagement": .home]
        precondition(!campaigns.isEmpty)
        for campaign in campaigns {
            precondition(AppLink.parse(URL(string: campaign.deepLink)!) != nil, "Every current backend campaign template needs a native route")
            precondition(payload(["deep_link": campaign.deepLink]) == targets[campaign.key], campaign.key)
        }
        let router = AppRouter()
        router.send("Old paid action", topic: "Love")
        router.open(payload(["question": "Draft only"]))
        precondition(router.tab == .ask && router.askPrefill == "Draft only" && !router.askSendNow && router.askTopic == nil)
        router.send("Another pending action", topic: "Love")
        router.open(payload(["deep_link": "orbitara://tarot"]))
        precondition(router.tab == .explore && router.explorePage == "tarot" && !router.askSendNow)
        router.open(payload([:], id: "orbitara.daily.night.2026-10-30"))
        precondition(router.tab == .journal && !router.askSendNow && router.explorePage == nil && router.askPrefill == nil)
        router.homeSection = "moon"; router.wellnessPage = "sound"; router.inviteRequested = true
        router.open(payload(["deep_link": "orbitara://home"]))
        precondition(router.tab == .home && router.homeSection == nil && router.wellnessPage == nil && !router.inviteRequested)

        router.send("Old account question", topic: "Love")
        router.cancelAutomaticSend()
        precondition(!router.askSendNow && router.askTopic == nil)
        router.homeSection = "moon"; router.wellnessPage = "orba"; router.skyEventID = "old-event"; router.inviteRequested = true
        router.resetForSignOut()
        precondition(router.tab == .home && router.askPrefill == nil && router.homeSection == nil && router.wellnessPage == nil &&
                     router.explorePage == nil && router.skyEventID == nil && !router.inviteRequested)

        let h = RegistrationHarness(), store: PushRegistrationStore
        store = h.make()
        await store.refresh()
        precondition(h.writes.count == 1 && h.writes[0].0 == "reader-A")
        h.writes = []; h.permission = false
        let count = h.tokenCalls
        await store.refresh(); precondition(h.tokenCalls == count && h.writes.isEmpty)
        h.owner = nil; let permissions = h.permissionCalls
        await store.refresh(); precondition(h.permissionCalls == permissions)
        h.owner = "reader-A"; h.permission = true
        h.onPermission = { h.owner = "reader-B" }
        await store.refresh(); precondition(h.writes.isEmpty && h.tokenCalls == count)
        h.onPermission = nil; h.owner = "reader-A"
        h.onToken = { h.owner = "reader-B" }
        await store.refresh(); precondition(h.writes.isEmpty)
        h.onToken = nil; h.owner = "reader-A"
        for invalid in ["", "bad token", "bad\u{0}token", String(repeating: "x", count: 4097)] {
            h.token = invalid; await store.refresh(); precondition(h.writes.isEmpty)
        }
        h.token = nil; await store.refresh(); precondition(h.writes.isEmpty)
        let beforeProvided = h.tokenCalls
        await store.refresh(providedToken: "rotated-token")
        precondition(h.tokenCalls == beforeProvided && h.writes.last?.1 == "rotated-token", "Delegate callbacks must not fetch a token recursively")
        h.writes = []; h.pausesToken = true
        let nextIndex = h.tokenCalls
        let old = Task { await store.refresh() }; await h.waitFor(nextIndex + 1)
        h.owner = "reader-B"
        let current = Task { await store.refresh() }; await h.waitFor(nextIndex + 2)
        h.paused.removeValue(forKey: nextIndex)!.resume(returning: "late-A-token"); await old.value
        precondition(h.writes.isEmpty)
        h.paused.removeValue(forKey: nextIndex + 1)!.resume(returning: "B-token"); await current.value
        precondition(h.writes.count == 1 && h.writes[0].0 == "reader-B")
        h.writes = []
        let cancelIndex = h.tokenCalls
        let pending = Task { await store.refresh() }; await h.waitFor(cancelIndex + 1)
        store.cancel(); h.paused.removeValue(forKey: cancelIndex)!.resume(returning: "cancelled-token"); await pending.value
        precondition(h.writes.isEmpty)
        let taskIndex = h.tokenCalls
        let cancelled = Task { await store.refresh() }; await h.waitFor(taskIndex + 1)
        cancelled.cancel(); h.paused.removeValue(forKey: taskIndex)!.resume(returning: "cancelled-task-token"); await cancelled.value
        precondition(h.writes.isEmpty && h.paused.isEmpty)
        print("Push checks passed: real payload/router behavior, draft-only questions, local reminder destinations, malformed/external routes, permission and account gates, rotated tokens, stale callbacks and cancellation. All transport is fake; no notification, account or cloud write was used.")
    }
}
