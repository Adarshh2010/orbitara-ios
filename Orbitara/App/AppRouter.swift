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
    var homeSection: String?
    var wellnessPage: String?
    var explorePage: String?
    var skyEventID: String?
    var inviteRequested = false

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
        case .numerology: explorePage = "numerology"; tab = .explore
        case .skyEvent(let id): explorePage = nil; wellnessPage = nil; skyEventID = id; tab = .explore
        case .invite(let code):
            if let code { ReferralStore.shared.capture(code) }
            inviteRequested = true
            tab = .profile
        case .ask(let question):
            askSendNow = false
            askTopic = nil
            askPrefill = question
            tab = .ask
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
        if let page = DebugLaunch.page, ["tarot", "palm", "compatibility", "year2027", "birthChart", "numerology", "sky", "events", "reads"].contains(page) {
            explorePage = page
            tab = .explore
        }
        #endif
    }

    /// An identity transition must never carry an automatic paid action to the next reader.
    func cancelAutomaticSend() {
        askSendNow = false
        askTopic = nil
    }

    private func clearPendingNavigation() {
        cancelAutomaticSend()
        askPrefill = nil; homeSection = nil; wellnessPage = nil; explorePage = nil
        skyEventID = nil; inviteRequested = false
    }

    func resetForSignOut() {
        clearPendingNavigation()
        tab = .home
    }

    func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { askPrefill = String(trimmed.prefix(6000)) }
        askSendNow = false
        tab = .ask
    }

    /// Opens Ask on [topic] and sends [question] at once (Android: autoSubmitQuestion).
    func send(_ question: String, topic: String?) {
        askPrefill = String(question.prefix(300))
        askSendNow = true
        askTopic = topic
        tab = .ask
    }
}
