import Foundation
import OrbitaraCore

extension TarotDailyStore { static let shared = TarotDailyStore(defaults: .standard) }
extension TarotSessionModel {
    static func live() -> TarotSessionModel {
        TarotSessionModel(account: { AuthService.shared.accountKey }, today: { DailyHoroscopeService.dateKey() },
            pro: { AccountState.shared.isPremium }, catalog: Set(TarotDataKt.FULL_TAROT_DECK.map(\.id)),
            read: { TarotDailyStore.shared.load(uid: $0) }, write: { try TarotDailyStore.shared.save(uid: $0, record: $1) },
            restore: { record, day in TarotSessionPolicy.shared.restoredCard(savedDay: record?.day, savedId: record?.cardID, today: day) },
            draw: { count in
                guard let raw = TarotSessionPolicy.shared.drawIdsJson(count: Int32(count)) else { return [] }
                return (try? JSONDecoder().decode([String].self, from: Data(raw.utf8))) ?? []
            })
    }
}
