import Observation
import SwiftUI

/// Which tab is open, and a question waiting for Ask (Android: MainNavigationState and
/// SubscriptionManager.prefillQuestion). Buttons across the app hand a question to Ask this way.
@MainActor @Observable
final class AppRouter {
    /// The one router, so Siri and Shortcuts can open a tab or hand Ask a question.
    static let shared = AppRouter()

    var tab: MainTabView.Destination = .home
    /// Set by "Ask about…" buttons; Ask takes it and clears it.
    var askPrefill: String?
    /// True when Ask should send [askPrefill] straight away ("Ask this"), not just fill the box.
    var askSendNow = false
    /// The Ask topic tab to open on, when the question came from a topic.
    var askTopic: String?
    private(set) var askDraftID: UUID?
    var homeSection: String?
    var wellnessPage: String?
    var explorePage: String?
    var skyEventID: String?
    var birthChartPoint: String?
    var dailyLoopStory: DailyLoopContent.Destination?
    var dailyLoopReadID: String?
    var inviteRequested = false
    /// Pro was asked for from outside a page (the NEW15 note): the tab view opens it.
    var proRequested = false
    /// A question for a new Journal page ("Write about it"); the Journal takes it and clears it.
    var journalPrompt: String?
    private(set) var savedReadingsRequest: ProfileSessionLease?

    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let link = AppLink.parse(url) else { return false }
        open(link)
        return true
    }

    func open(_ link: AppLink) {
        clearPendingNavigation()
        switch link {
        case .home: tab = .home
        case .moon: homeSection = "moon"; tab = .home
        case .journal: tab = .journal
        case .explore: tab = .explore
        case .profile: tab = .profile
        case .orba: wellnessPage = "orba"; tab = .explore
        case .sound: wellnessPage = "sound"; tab = .explore
        case .tarot: explorePage = "tarot"; tab = .explore
        case .palm: explorePage = "palm"; tab = .explore
        case .compatibility: explorePage = "compatibility"; tab = .explore
        case .year2027: explorePage = "year2027"; tab = .explore
        case .birthChart: explorePage = "birthChart"; tab = .explore
        case .bigThree(let point): birthChartPoint = point; explorePage = "birthChart"; tab = .explore
        case .chartStudio: explorePage = "chartStudio"; tab = .explore
        case .numerology: explorePage = "numerology"; tab = .explore
        case .week: explorePage = "week"; tab = .explore
        case .skyAhead: explorePage = "skyAhead"; tab = .explore
        case .moonRitual: explorePage = "moonRitual"; tab = .explore
        case .pro: proRequested = true
        case .sky: explorePage = "sky"; tab = .explore
        case .skyEvents: explorePage = "events"; tab = .explore
        case .skyEvent(let id): skyEventID = id; tab = .explore
        case .read(let id): dailyLoopReadID = id; tab = .explore
        case .invite(let code):
            if let code { ReferralStore.shared.capture(code) }
            inviteRequested = true
            tab = .profile
        case .ask(let question):
            askSendNow = false
            askTopic = nil
            askPrefill = question
            askDraftID = question == nil ? nil : UUID()
            tab = .ask
        }
    }

    /// Opens the Journal on a new page that starts with [prompt].
    func writeAbout(_ prompt: String) {
        savedReadingsRequest = nil
        journalPrompt = prompt
        tab = .journal
    }

    func openSavedReadings(for lease: ProfileSessionLease) {
        journalPrompt = nil
        savedReadingsRequest = lease
        tab = .journal
    }

    func takeSavedReadingsRequest(for lease: ProfileSessionLease) -> Bool {
        guard tab == .journal, let request = savedReadingsRequest else { return false }
        savedReadingsRequest = nil
        return request == lease
    }

    func openDailyLoop(_ destination: DailyLoopContent.Destination) {
        switch destination {
        case .today: open(.home)
        case .tarot: open(.tarot)
        case .journal: open(.journal)
        case .compatibility:
            open(.explore)
            explorePage = "dailyMatch"
        case .skyEvent(let id): open(.skyEvent(id))
        case .ask(let question): open(.ask(question))
        case .sky: open(.sky)
        case .read(let id): open(.read(id))
        case .signStory:
            open(.explore)
            dailyLoopStory = destination
        }
    }

    init() {
        switch DebugLaunch.tab {
        case "ask": tab = .ask
        case "journal": tab = .journal
        case "explore": tab = .explore
        case "profile": tab = .profile
        default: break
        }
        #if DEBUG
        if let page = DebugLaunch.page, ["tarot", "palm", "compatibility", "year2027", "birthChart", "numerology", "sky", "events", "reads", "skyAhead", "week", "moonRitual"].contains(page) {
            explorePage = page == "compatibility" && UserDefaults.standard.string(forKey: "orbitaraCompatRead") != nil
                ? "yourPerson" : page
            tab = .explore
        }
        #endif
    }

    /// Questions prepared by one reader are cleared when the account changes.
    func cancelAutomaticSend() {
        askPrefill = nil
        askSendNow = false
        askTopic = nil
        askDraftID = nil
    }

    private func clearPendingNavigation() {
        cancelAutomaticSend()
        homeSection = nil; wellnessPage = nil; explorePage = nil
        skyEventID = nil; birthChartPoint = nil; inviteRequested = false; proRequested = false
        dailyLoopStory = nil
        dailyLoopReadID = nil
        savedReadingsRequest = nil
    }

    func resetForSignOut() {
        clearPendingNavigation()
        tab = .home
    }

    func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { askPrefill = String(trimmed.prefix(6000)) }
        askSendNow = false
        askDraftID = nil
        tab = .ask
    }

    func ask(_ question: String, topic: String) {
        open(.ask(question))
        askTopic = topic
    }

    /// A suggested question that requires confirmation before replacing any text in Ask.
    func askDraft(_ question: String) {
        askDraft(question, topic: "Growth")
    }

    func askDraft(_ question: String, topic: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        ask(String(trimmed.prefix(6000)), topic: topic)
    }

    /// Opens Ask on [topic] and sends [question] at once (Android: autoSubmitQuestion).
    func send(_ question: String, topic: String?) {
        askPrefill = String(question.prefix(300))
        askSendNow = true
        askTopic = topic
        askDraftID = nil
        tab = .ask
    }
}
