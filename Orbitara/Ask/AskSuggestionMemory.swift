import Foundation
import Observation
import OrbitaraCore

/// The questions Ask has recently suggested and the ones the reader asked, newest first, so the
/// suggestions on Ask's empty page are new on every visit (Android: AskSuggestionMemory.kt).
/// Kept on the device: a courtesy, not account data.
enum AskSuggestionMemory {
    private static let key = "orbitara.ask.recentSuggestions"
    private static let limit = 40

    static func recent() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    /// Adds [questions] as the newest, dropping older copies and anything past the limit.
    static func remember(_ questions: [String]) {
        let fresh = questions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !fresh.isEmpty else { return }
        let keys = Set(fresh.map(sameKey))
        let kept = recent().filter { !keys.contains(sameKey($0)) }
        UserDefaults.standard.set(Array((fresh + kept).prefix(limit)), forKey: key)
    }

    /// [questions] with the recently shown or asked ones moved to the end, order otherwise kept.
    static func unseenFirst(_ questions: [String]) -> [String] {
        let seen = Set(recent().map(sameKey))
        return questions.filter { !seen.contains(sameKey($0)) } + questions.filter { seen.contains(sameKey($0)) }
    }

    static func sameKey(_ question: String) -> String {
        FeaturedQuestions.shared.sameQuestionKey(question: question)
    }
}

/// Every question this reader has asked, as fingerprints, so none is put in front of them again on
/// Today, Ask or a notification (Android: AskedQuestions.kt). The library keeps every question.
@MainActor @Observable
final class AskedMemory {
    static let shared = AskedMemory()
    private(set) var count = 0
    private var owner = ""

    private var key: String { "orbitara.asked.\(owner)" }

    private init() { activate(AuthService.shared.accountKey) }

    func activate(_ account: String) {
        guard account != owner else { return }
        owner = account
        AskedQuestions.shared.load(saved: UserDefaults.standard.stringArray(forKey: key) ?? [])
        count = AskedQuestions.shared.keys.count
    }

    func record(_ question: String) {
        activate(AuthService.shared.accountKey)
        UserDefaults.standard.set(AskedQuestions.shared.record(question: question), forKey: key)
        count = AskedQuestions.shared.keys.count
    }

    /// [questions] without the ones already asked; the whole list again once all have been.
    func unasked(_ questions: [String]) -> [String] {
        _ = count
        return AskedQuestions.shared.unasked(questions: questions)
    }
}
