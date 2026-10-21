import Foundation
import Observation

struct AskMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    let text: String
    var answer: AskAnswer?
}

/// A notice in place of an answer (Android: SystemNoticeCard), with Android's titles.
struct AskNotice {
    enum Kind { case retry, signIn, allowance, configuration }
    let kind: Kind
    let title: String
    let text: String
}

/// Process-only conversations, separated by topic and reset with the account identity.
@Observable
final class AskModel {
    var category = "Growth"
    var draft = ""
    private(set) var histories: [String: [AskMessage]] = [:]
    private(set) var isLoading = false
    private(set) var notice: AskNotice?
    var isPremium: Bool { AccountState.shared.isPremium }
    var questionsAvailable: Int? { AccountState.shared.questionsAvailable }
    var deepAnalysis = false
    private var owner = ""
    private var generation = UUID()
    private var pending: Pending?
    private var task: Task<Void, Never>?

    private struct Pending {
        let id: String
        let question: String
        let category: String
        let body: [String: Any]
    }

    var messages: [AskMessage] { histories[category] ?? [] }
    var followUps: [String] { messages.last?.answer?.followUps ?? [] }

    func setCategory(_ value: String) {
        guard !isLoading else { return }
        category = value
        notice = nil
        pending = nil
    }

    func reset(for account: String) {
        guard owner != account else { return }
        task?.cancel()
        task = nil
        generation = UUID()
        owner = account
        histories = [:]
        pending = nil
        notice = nil
        draft = ""
        isLoading = false
        deepAnalysis = false
        AccountState.shared.reset(for: account)
    }

    func refreshAccount() async {
        await AccountState.shared.refresh()
    }

    func submit(profile: UserProfile, question: String? = nil) {
        guard !isLoading else { return }
        let text = (question ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard text.count <= 6000, isPremium || text.split(whereSeparator: \.isWhitespace).count <= 300 else {
            notice = AskNotice(kind: .configuration, title: "A little shorter", text: "Keep your question to 300 words or fewer.")
            return
        }
        guard AuthService.shared.isSignedIn else {
            notice = AskNotice(kind: .signIn, title: "Sign in to ask", text: "Sign in to ask Orbitara a question. Your readings and questions are tied to your account.")
            return
        }
        guard category != "Intimacy" || isPremium else {
            notice = AskNotice(kind: .allowance, title: "Part of Orbitara Pro", text: "This reading is part of Orbitara Pro. App Store purchases are not available on iPhone yet.")
            return
        }
        var history: [[String: String]] = []
        var lastQuestion: String?
        for message in messages {
            if message.isUser { lastQuestion = message.text }
            else if let question = lastQuestion {
                history.append(["q": String(question.prefix(300)), "a": String(message.text.prefix(500))])
                lastQuestion = nil
            }
        }
        let id = UUID().uuidString.lowercased()
        let body: [String: Any] = [
            "prompt": text, "userName": profile.name, "category": category,
            "depth": isPremium && deepAnalysis ? "deep" : "brief", "metered": true,
            "requestId": id, "history": Array(history.suffix(4)),
            "language": "English", "systemOverride": AskContext.build(profile),
        ]
        pending = Pending(id: id, question: text, category: category, body: body)
        append(AskMessage(isUser: true, text: text), category: category)
        draft = ""
        sendPending()
    }

    func retry() {
        guard !isLoading, pending != nil else { return }
        // Keep the exact body and requestId: a lost response may already have been paid for.
        sendPending()
    }

    private func sendPending() {
        guard let pending else { return }
        let epoch = generation
        isLoading = true
        notice = nil
        task = Task {
            defer { if epoch == generation { isLoading = false } }
            guard await AuthService.shared.idToken() != nil else {
                guard epoch == generation else { return }
                notice = AskNotice(kind: .retry, title: "Couldn't complete that", text: "We couldn't connect to your account. Check your connection, then tap Retry.")
                return
            }
            let response = await BackendClient.send("ask", method: "POST", json: pending.body, timeout: 65)
            guard !Task.isCancelled, epoch == generation else { return }
            guard let response else {
                notice = AskNotice(kind: .retry, title: "You're offline", text: "Check your connection, then tap Retry. You weren't charged.")
                return
            }
            let json = (try? JSONSerialization.jsonObject(with: response.data) as? [String: Any]) ?? [:]
            if let account = json["account"] as? [String: Any] { AccountState.shared.apply(account) }
            switch response.status {
            case 200 ... 299:
                let answer = AskAnswer.parse(json["responseText"] as? String ?? "")
                guard !answer.text.isEmpty else {
                    notice = AskNotice(kind: .retry, title: "Taking a moment", text: "Your astrologer couldn't answer just now. Tap Retry in a moment. You weren't charged.")
                    return
                }
                append(AskMessage(isUser: false, text: answer.text, answer: answer), category: pending.category)
                self.pending = nil
            case 401:
                notice = AskNotice(kind: .retry, title: "Couldn't complete that", text: "We couldn't confirm it's you. Try again; if it keeps happening, sign out and back in.")
            case 402:
                notice = AskNotice(kind: .allowance, title: "You're out of questions", text: "You've used all your questions. App Store question packs are not available on iPhone yet.")
            case 403:
                notice = AskNotice(kind: .allowance, title: "Part of Orbitara Pro", text: "This reading is part of Orbitara Pro. App Store purchases are not available on iPhone yet.")
            case 409:
                notice = AskNotice(kind: .retry, title: "Taking a moment", text: "Your question is still being processed. Wait a moment, then tap Retry.")
            case 429:
                let capped = json["code"] as? String == "pro_daily_cap"
                notice = AskNotice(kind: capped ? .allowance : .retry, title: capped ? "Today's questions are used" : "Taking a moment", text: capped
                    ? "You've used today's Pro questions. They come back at midnight."
                    : "That's a lot at once. Try again in a minute.")
            default:
                notice = AskNotice(kind: .retry, title: "Taking a moment", text: "Your astrologer couldn't answer just now. Tap Retry in a moment. You weren't charged.")
            }
        }
    }

    private func append(_ message: AskMessage, category: String) {
        histories[category, default: []].append(message)
        histories[category] = Array((histories[category] ?? []).suffix(40))
    }

}
