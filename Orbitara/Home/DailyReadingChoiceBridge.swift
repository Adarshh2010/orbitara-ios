import Foundation
import OrbitaraCore

extension DailyReadingSelectionStore {
    static let shared = DailyReadingSelectionStore(defaults: .standard)
}

enum DailyReadingChoiceBridge {
    static func resolve(saved: String?, sun: String, chart: ChartSnapshot?) -> DailyReadingChoice? {
        let raw = DailyReadingSelectionPolicy.shared.resolveJson(saved: saved, legacyRising: false,
            sun: sun, moon: chart?.moon, rising: chart?.rising)
        return try? JSONDecoder().decode(DailyReadingChoice.self, from: Data(raw.utf8))
    }

    /// Used by the existing reminder scheduler; nothing is fetched or generated on the server.
    static func sign(profile: UserProfile) async -> String? {
        let owner = AuthService.shared.accountKey
        let saved = DailyReadingSelectionStore.shared.saved
        let sun = SunSign.name(month: profile.birthMonth, day: profile.birthDay)
        let needsChart = resolve(saved: saved, sun: sun, chart: nil)?.requested != "SUN"
        let chart = needsChart ? await ChartSnapshotBridge.prepare(ChartBirthInput(profile)) : nil
        guard !Task.isCancelled, owner == AuthService.shared.accountKey,
              profile == ProfileStore.shared.profile, saved == DailyReadingSelectionStore.shared.saved else { return nil }
        return resolve(saved: saved, sun: sun, chart: chart)?.sign
    }
}
