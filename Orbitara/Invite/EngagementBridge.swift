import Foundation
import OrbitaraCore

struct SharedEngagementRules: EngagementRules {
    private func encode<T: Encodable>(_ value: T) -> String { String(data: (try? JSONEncoder().encode(value)) ?? Data(), encoding: .utf8) ?? "" }
    private func decode<T: Decodable>(_ raw: String?) -> T? { raw.flatMap { try? JSONDecoder().decode(T.self, from: Data($0.utf8)) } }
    func review(_ state: ReviewBudget, now: Int64, trigger: String, version: String, setbackAt: Int64) -> ReviewDecision? {
        decode(EngagementPolicy.shared.reviewJson(state: encode(state), now: now, trigger: trigger, version: version, setbackAt: setbackAt))
    }
    func completed(_ state: CompletedReadings, day: String, requestID: String) -> ReadingMoment? {
        decode(EngagementPolicy.shared.completedJson(state: encode(state), day: day, requestId: requestID))
    }
}
extension EngagementStore {
    static let shared = EngagementStore(defaults: .standard, rules: SharedEngagementRules(),
        account: { AuthService.shared.accountKey }, signedIn: { AuthService.shared.isSignedIn },
        now: { Int64(Date().timeIntervalSince1970 * 1000) }, day: { DailyHoroscopeService.dateKey() },
        version: { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" })
}
extension DailyPracticeRecorder {
    static let shared = DailyPracticeRecorder(account: { AuthService.shared.accountKey }, today: { DailyHoroscopeService.dateKey() },
        contains: { id in JournalStore.shared.entries.contains { $0.id == id } },
        write: { id, text in
            try JournalStore.shared.save(JournalEntry(id: id, content: "Done today: \(text)", mood: .calm, astrologicalContext: "One thing to do"))
        })
}
