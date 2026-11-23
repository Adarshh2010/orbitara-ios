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
    func load(uid: String, day: String) -> TarotDailyRecord? {
        for key in [Self.prefix(uid) + day, Self.legacyKey(uid)] {
            if let data = defaults.data(forKey: key),
               let record = try? JSONDecoder().decode(TarotDailyRecord.self, from: data), record.day == day {
                return record
            }
        }
        return nil
    }
    func save(uid: String, record: TarotDailyRecord) throws {
        defaults.set(try JSONEncoder().encode(record), forKey: Self.prefix(uid) + record.day)
    }
    func clear(uid: String) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.prefix(uid)) {
            defaults.removeObject(forKey: key)
        }
        defaults.removeObject(forKey: Self.legacyKey(uid))
    }
    private static func prefix(_ uid: String) -> String { "orbitara.tarot.receipt.\(uid.utf8.count):\(uid)." }
    private static func legacyKey(_ uid: String) -> String { "orbitara.tarot.daily.\(uid)" }
}
