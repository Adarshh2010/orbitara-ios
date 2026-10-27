import Foundation

nonisolated struct TarotDailyRecord: Codable, Equatable { let day: String; let cardID: String }

/// Only the daily card ID/date persists. A spread's question and cards remain process-only.
@MainActor final class TarotDailyStore {
    private let defaults: UserDefaults
    init(defaults: UserDefaults) {
        self.defaults = defaults
        // The old device-wide record has no owner. Never assign it to a new account.
        defaults.removeObject(forKey: "orbitara.tarot.lastDailyDate")
        defaults.removeObject(forKey: "orbitara.tarot.lastDailyId")
    }
    func load(uid: String) -> TarotDailyRecord? {
        defaults.data(forKey: Self.key(uid)).flatMap { try? JSONDecoder().decode(TarotDailyRecord.self, from: $0) }
    }
    func save(uid: String, record: TarotDailyRecord) throws {
        defaults.set(try JSONEncoder().encode(record), forKey: Self.key(uid))
    }
    func clear(uid: String) { defaults.removeObject(forKey: Self.key(uid)) }
    private static func key(_ uid: String) -> String { "orbitara.tarot.daily.\(uid)" }
}
