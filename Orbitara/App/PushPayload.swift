import Foundation

/// Notification data can navigate or fill a draft; it cannot execute a paid action or open a website.
nonisolated struct PushPayload: Equatable, Sendable {
    let destination: AppLink

    init(userInfo: [AnyHashable: Any], requestIdentifier: String) {
        for key in ["auto_ask_question", "extra_auto_ask_question", "question"] {
            if let raw = userInfo[key] as? String {
                let question = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !question.isEmpty {
                    destination = .ask(String(question.prefix(6000)))
                    return
                }
            }
        }
        for key in ["deepLink", "deep_link"] {
            if let raw = userInfo[key] as? String {
                let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if text.count <= 300, let url = URL(string: text), let link = AppLink.parse(url) {
                    destination = link
                    return
                }
            }
        }
        destination = requestIdentifier.hasPrefix("orbitara.daily.night.") ? .journal : .home
    }
}
