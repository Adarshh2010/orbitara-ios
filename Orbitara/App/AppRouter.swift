import Observation
import SwiftUI

/// Which tab is open, and a question waiting for Ask (Android: MainNavigationState and
/// SubscriptionManager.prefillQuestion). Buttons across the app hand a question to Ask this way.
@Observable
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

    init() {
        switch DebugLaunch.tab {
        case "ask": tab = .ask
        case "journal": tab = .journal
        case "explore": tab = .explore
        case "profile": tab = .profile
        default: break
        }
    }

    func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { askPrefill = String(trimmed.prefix(300)) }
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
