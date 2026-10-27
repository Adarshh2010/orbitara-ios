import Foundation
import OrbitaraCore

struct SharedDailyPracticeRules: DailyPracticeRules {
    func choose(_ request: PracticeRequest) -> PracticeSelection? {
        guard let data = try? JSONEncoder().encode(request),
              let raw = DailyPracticePolicy.shared.chooseJson(request: String(decoding: data, as: UTF8.self)) else { return nil }
        return try? JSONDecoder().decode(PracticeSelection.self, from: Data(raw.utf8))
    }
}
extension DailyPracticeStore {
    static let shared = DailyPracticeStore(defaults: .standard, account: { AuthService.shared.accountKey },
        today: { DailyHoroscopeService.dateKey() }, rules: SharedDailyPracticeRules())
    static var inIndia: Bool {
        Locale.current.region?.identifier.uppercased() == "IN" || ["Asia/Kolkata", "Asia/Calcutta"].contains(TimeZone.current.identifier)
    }
}
