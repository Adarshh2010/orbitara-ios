import Observation
import SwiftUI

/// Which tab is open, and a question waiting for Ask (Android: MainNavigationState and
/// SubscriptionManager.prefillQuestion). Buttons across the app hand a question to Ask this way.
@Observable
final class AppRouter {
    var tab: MainTabView.Destination = .home
    /// Set by "Ask about…" buttons; Ask takes it and clears it.
    var askPrefill: String?

    func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { askPrefill = String(trimmed.prefix(300)) }
        tab = .ask
    }
}
