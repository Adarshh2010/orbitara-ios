import Foundation

/// `version` is the app version the last ask was spent on (one ask per version); budgets saved
/// before it existed decode with an empty one.
struct ReviewBudget: Codable, Equatable {
    var firstSeen: Int64; var lastAsked: Int64 = 0; var asks = 0; var version = ""
    init(firstSeen: Int64, lastAsked: Int64 = 0, asks: Int = 0, version: String = "") {
        self.firstSeen = firstSeen; self.lastAsked = lastAsked; self.asks = asks; self.version = version
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        firstSeen = try c.decode(Int64.self, forKey: .firstSeen)
        lastAsked = try c.decodeIfPresent(Int64.self, forKey: .lastAsked) ?? 0
        asks = try c.decodeIfPresent(Int.self, forKey: .asks) ?? 0
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
    }
}
struct ReviewDecision: Decodable { let state: ReviewBudget; let request: Bool }
struct CompletedReadings: Codable, Equatable { var day = ""; var count = 0; var recent: [String] = [] }
struct ReadingMoment: Decodable { let state: CompletedReadings; let invite: Bool; let line: String? }

@MainActor protocol EngagementRules {
    func review(_ state: ReviewBudget, now: Int64, trigger: String, version: String, setbackAt: Int64) -> ReviewDecision?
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
    private let version: () -> String
    /// When the reader last met an error or closed a paywall, in this launch (shared rules: no
    /// review prompt for half an hour after). In memory only; a fresh launch is a fresh mood.
    var setbackAt: Int64 = 0
    private static let reviewKey = "orbitara.review.budget"
    private static func readingsKey(_ uid: String) -> String { "orbitara.ask.completed.\(uid)" }

    init(defaults: UserDefaults, rules: any EngagementRules, account: @escaping () -> String,
         signedIn: @escaping () -> Bool, now: @escaping () -> Int64, day: @escaping () -> String,
         version: @escaping () -> String = { "" }) {
        self.defaults = defaults; self.rules = rules; self.account = account; self.signedIn = signedIn; self.now = now; self.day = day; self.version = version
        if defaults.data(forKey: Self.reviewKey) == nil { save(ReviewBudget(firstSeen: now()), key: Self.reviewKey) }
    }
    func claimReview(owner: String, trigger: String) -> Bool {
        guard owner == account(), let state: ReviewBudget = load(Self.reviewKey),
              let decision = rules.review(state, now: now(), trigger: trigger, version: version(), setbackAt: setbackAt) else { return false }
        save(decision.state, key: Self.reviewKey) // Spend before requesting: StoreKit may choose to show nothing.
        return decision.request
    }
    /// An error the reader saw, or a paywall they closed without buying.
    func noteSetback() { setbackAt = now() }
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
