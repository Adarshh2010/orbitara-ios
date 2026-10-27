import Foundation

struct ReviewBudget: Codable, Equatable { var firstSeen: Int64; var lastAsked: Int64 = 0; var asks = 0 }
struct ReviewDecision: Decodable { let state: ReviewBudget; let request: Bool }
struct CompletedReadings: Codable, Equatable { var day = ""; var count = 0; var recent: [String] = [] }
struct ReadingMoment: Decodable { let state: CompletedReadings; let invite: Bool; let line: String? }

@MainActor protocol EngagementRules {
    func review(_ state: ReviewBudget, now: Int64, trigger: String) -> ReviewDecision?
    func completed(_ state: CompletedReadings, day: String, requestID: String) -> ReadingMoment?
}

/// Only counters and bounded opaque request IDs are persisted; questions and answers stay out.
@MainActor final class EngagementStore {
    private let defaults: UserDefaults
    private let rules: any EngagementRules
    private let account: () -> String
    private let signedIn: () -> Bool
    private let now: () -> Int64
    private let day: () -> String
    private static let reviewKey = "orbitara.review.budget"
    private static func readingsKey(_ uid: String) -> String { "orbitara.ask.completed.\(uid)" }

    init(defaults: UserDefaults, rules: any EngagementRules, account: @escaping () -> String,
         signedIn: @escaping () -> Bool, now: @escaping () -> Int64, day: @escaping () -> String) {
        self.defaults = defaults; self.rules = rules; self.account = account; self.signedIn = signedIn; self.now = now; self.day = day
        if defaults.data(forKey: Self.reviewKey) == nil { save(ReviewBudget(firstSeen: now()), key: Self.reviewKey) }
    }
    func claimReview(owner: String, trigger: String) -> Bool {
        guard owner == account(), let state: ReviewBudget = load(Self.reviewKey),
              let decision = rules.review(state, now: now(), trigger: trigger) else { return false }
        save(decision.state, key: Self.reviewKey) // Spend before requesting: StoreKit may choose to show nothing.
        return decision.request
    }
    func recordReading(owner: String, requestID: String) -> ReadingMoment? {
        guard owner == account(), signedIn() else { return nil }
        let key = Self.readingsKey(owner)
        let state: CompletedReadings = load(key) ?? CompletedReadings()
        guard let moment = rules.completed(state, day: day(), requestID: requestID) else { return nil }
        save(moment.state, key: key)
        return moment
    }
    func clearAccount(uid: String) { defaults.removeObject(forKey: Self.readingsKey(uid)) }
    private func load<T: Decodable>(_ key: String) -> T? { defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private func save<T: Encodable>(_ value: T, key: String) { defaults.set(try? JSONEncoder().encode(value), forKey: key) }
}
