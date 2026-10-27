import Foundation

enum DebugLaunch { static let tab: String? = nil }
enum MainTabView { enum Destination { case home, ask, journal, explore, profile } }
@MainActor final class ReferralStore {
    static let shared = ReferralStore()
    var codes: [String] = []
    func capture(_ code: String) { codes.append(code) }
}

@main enum AppRouterChecks {
    @MainActor static func main() {
        let router = AppRouter()
        router.send("Private draft", topic: "Love")
        precondition(router.askSendNow)
        precondition(router.open(URL(string: "orbitara://sky-event?id=full_2026-10-26")!))
        precondition(router.tab == .explore && router.skyEventID == "full_2026-10-26" && !router.askSendNow)
        precondition(router.open(URL(string: "orbitara://moon")!) && router.skyEventID == nil && router.tab == .home && router.homeSection == "moon")
        router.explorePage = "tarot"; router.wellnessPage = "sound"
        precondition(router.open(URL(string: "orbitara://sky-event?id=rx_mercury_2026-10-24")!))
        precondition(router.explorePage == nil && router.wellnessPage == nil)
        precondition(router.open(URL(string: "orbitara://ask?question=Review%20this")!))
        precondition(router.skyEventID == nil && router.askPrefill == "Review this" && !router.askSendNow && router.askTopic == nil)
        precondition(!router.open(URL(string: "orbitara://sky-event?id=x%2Fy")!))
        precondition(router.open(URL(string: "orbitara://invite?ref=ABCD1234")!))
        precondition(ReferralStore.shared.codes == ["ABCD1234"] && router.inviteRequested)
        print("Router checks passed: activity destinations, latest route wins, draft-only URLs and preserved invite capture")
    }
}
