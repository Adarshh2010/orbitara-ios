import Foundation
import OrbitaraCore

enum ReadingHistoryBridge {
    static func merge(_ days: [KeptReading], _ day: KeptReading) -> [KeptReading]? {
        guard let old = try? JSONEncoder().encode(days), let next = try? JSONEncoder().encode(day),
              let oldJSON = String(data: old, encoding: .utf8), let nextJSON = String(data: next, encoding: .utf8),
              let result = ReadingRecordPolicy.shared.recordJson(existing: oldJSON, incoming: nextJSON) else { return nil }
        return try? JSONDecoder().decode([KeptReading].self, from: Data(result.utf8))
    }
}

extension ReadingRecordStore {
    static let shared = ReadingRecordStore(storage: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        .map { ReadingRecordStorage(directory: $0.appendingPathComponent("ReadingRecord", isDirectory: true)) },
        account: { AuthService.shared.accountKey }, merge: ReadingHistoryBridge.merge)
}

extension ReadingTimelineModel {
    static func live() -> ReadingTimelineModel {
        ReadingTimelineModel(account: { AuthService.shared.accountKey }, records: .shared,
            dates: { ReadingRecordPolicy.shared.window(today: $0) },
            cached: { sign, date in
                DailyHoroscopeService.cached(sign: sign, date: date).map { PublishedReading(headline: $0.headline, text: $0.text) }
            }, fetch: { sign, date in
                let owner = AuthService.shared.accountKey
                let token = AuthService.shared.user == nil ? nil : await AuthService.shared.idToken()
                guard owner == AuthService.shared.accountKey, !Task.isCancelled else { return nil }
                return await PublishedReadingService(base: BackendConfig.url, token: token, clientID: ClientID.current)
                    .fetch(sign: sign, date: date)
            })
    }
}
