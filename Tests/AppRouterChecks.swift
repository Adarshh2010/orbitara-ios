import Foundation

enum DebugLaunch { static let tab: String? = nil }
enum MainTabView { enum Destination { case home, ask, journal, explore, profile } }
struct UserProfile {}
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
        precondition(router.askDraftID != nil, "A link must ask before replacing written text")
        precondition(!router.open(URL(string: "orbitara://sky-event?id=x%2Fy")!))
        precondition(router.open(URL(string: "orbitara://invite?ref=ABCD1234")!))
        precondition(ReferralStore.shared.codes == ["ABCD1234"] && router.inviteRequested)
        router.openDailyLoop(.signStory(.moon, "Taurus"))
        precondition(router.tab == .explore && router.dailyLoopStory == .signStory(.moon, "Taurus"))
        router.openDailyLoop(.read("moon"))
        precondition(router.dailyLoopStory == nil && router.dailyLoopReadID == "moon")
        router.openDailyLoop(.compatibility)
        precondition(router.tab == .explore && router.explorePage == "dailyMatch" && router.dailyLoopReadID == nil)
        precondition(router.open(URL(string: "orbitara://match")!) && router.explorePage == "compatibility")
        router.openDailyLoop(.read("moon"))
        router.send("Previous automatic action", topic: "Love")
        router.openDailyLoop(.ask("Review this question"))
        precondition(router.dailyLoopReadID == nil && router.askPrefill == "Review this question" && !router.askSendNow)
        router.ask("How are things between me and Sam right now?", topic: "Love")
        precondition(router.askTopic == "Love" && router.askPrefill?.contains("Sam") == true && !router.askSendNow)
        router.cancelAutomaticSend()
        precondition(router.askPrefill == nil && router.askTopic == nil)
        router.send("Earlier automatic action", topic: "Love")
        router.askDraft("Private reflection")
        let draftID = router.askDraftID
        precondition(router.tab == .ask && router.askTopic == "Growth" && router.askPrefill == "Private reflection")
        precondition(draftID != nil && !router.askSendNow)
        router.askDraft(" ")
        precondition(router.askDraftID == draftID && router.askPrefill == "Private reflection")
        router.askDraft("  What does Saturn in Aries mean for me right now? ")
        precondition(router.askDraftID != draftID && !router.askSendNow, "A later guide must invalidate the earlier prompt")
        precondition(router.askPrefill == "What does Saturn in Aries mean for me right now?" && router.askTopic == "Growth")
        let growthDraft = router.askDraftID
        router.askDraft("I’m an Aries Sun and they’re a Libra Sun.", topic: "Love")
        precondition(router.askDraftID != nil && router.askDraftID != growthDraft && !router.askSendNow)
        precondition(router.askTopic == "Love" && router.askPrefill == "I’m an Aries Sun and they’re a Libra Sun.")
        router.open(.ask("Another draft"))
        precondition(router.askDraftID != nil && !router.askSendNow)
        router.open(.bigThree("moon"))
        precondition(router.birthChartPoint == "moon" && router.explorePage == "birthChart")
        router.open(.chartStudio)
        precondition(router.birthChartPoint == nil && router.explorePage == "chartStudio")
        let lease = ProfileSessionLease(owner: "reader", epoch: UUID())
        router.writeAbout("Earlier writing prompt")
        router.openSavedReadings(for: lease)
        precondition(router.tab == .journal && router.journalPrompt == nil)
        precondition(router.takeSavedReadingsRequest(for: lease) && !router.takeSavedReadingsRequest(for: lease))
        router.openSavedReadings(for: lease)
        let newLease = ProfileSessionLease(owner: lease.owner, epoch: UUID())
        precondition(!router.takeSavedReadingsRequest(for: newLease) && router.savedReadingsRequest == nil)
        router.openSavedReadings(for: lease)
        router.resetForSignOut()
        precondition(router.explorePage == nil && router.askDraftID == nil && router.savedReadingsRequest == nil && router.tab == .home)
        print("Router checks passed: activity destinations, latest route wins, draft-only URLs and preserved invite capture")
    }
}
