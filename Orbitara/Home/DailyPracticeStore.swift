import Foundation

nonisolated struct PracticeRequest: Codable, Equatable, Sendable {
    let identity: String, day: String, birthYear: String?, focus: String
    let inIndia: Bool
    let history: [String: String]
}
nonisolated struct PracticeSelection: Codable, Equatable, Sendable {
    let day: String, text: String
    let history: [String: String]
}
@MainActor protocol DailyPracticeRules { func choose(_ request: PracticeRequest) -> PracticeSelection? }

/// Only the authored line/date history is cached per UID. No focus, age or journal words persist.
@MainActor final class DailyPracticeStore {
    private let defaults: UserDefaults
    private let account: () -> String
    private let today: () -> String
    private let rules: any DailyPracticeRules
    private let installID: String
    init(defaults: UserDefaults, account: @escaping () -> String, today: @escaping () -> String, rules: any DailyPracticeRules) {
        self.defaults = defaults; self.account = account; self.today = today; self.rules = rules
        if let existing = defaults.string(forKey: "orbitara.practice.install") { installID = existing }
        else { let value = UUID().uuidString.lowercased(); defaults.set(value, forKey: "orbitara.practice.install"); installID = value }
    }
    func line(owner: String, day: String, birthYear: String?, focus: String, inIndia: Bool) -> String? {
        guard owner == account(), day == today(), !day.isEmpty else { return nil }
        let key = Self.key(owner)
        let history: [String: String] = defaults.data(forKey: key).flatMap { data in
            return try? JSONDecoder().decode([String: String].self, from: data)
        } ?? [:]
        let request = PracticeRequest(identity: owner == "local" ? installID : owner, day: day, birthYear: birthYear, focus: focus, inIndia: inIndia, history: history)
        guard let selection = rules.choose(request), owner == account(), day == today(), selection.day == day,
              !selection.text.isEmpty, selection.history[day] == selection.text else { return nil }
        defaults.set(try? JSONEncoder().encode(selection.history), forKey: key)
        return selection.text
    }
    func clearAccount(uid: String) { defaults.removeObject(forKey: Self.key(uid)) }
    private static func key(_ uid: String) -> String { "orbitara.practice.days.\(uid)" }
}
