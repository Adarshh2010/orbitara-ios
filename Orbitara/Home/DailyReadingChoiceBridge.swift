import Foundation
import OrbitaraCore

extension DailyReadingSelectionStore {
    static let shared = DailyReadingSelectionStore(defaults: .standard)
}

enum DailyReadingChoiceBridge {
    static func guide(_ choice: DailyReadingChoice) -> ReadingBasisGuideData? {
        guard let sign = choice.sign,
              let raw = ReadingBasisGuide.shared.presentJson(basis: choice.selected, sign: sign) else { return nil }
        return try? JSONDecoder().decode(ReadingBasisGuideData.self, from: Data(raw.utf8))
    }
    static func resolve(saved: String?, sun: String, chart: ChartSnapshot?) -> DailyReadingChoice? {
        let raw = DailyReadingSelectionPolicy.shared.resolveJson(saved: saved, legacyRising: false,
            sun: chart?.sun ?? sun, moon: chart?.moon, rising: chart?.rising)
        return try? JSONDecoder().decode(DailyReadingChoice.self, from: Data(raw.utf8))
    }

    /// Used by the existing reminder scheduler; nothing is fetched or generated on the server.
    static func sign(profile: UserProfile) async -> String? {
        let owner = AuthService.shared.accountKey
        let saved = DailyReadingSelectionStore.shared.saved
        let sun = SunSign.name(profile: profile)
        let chart = await ChartSnapshotBridge.prepare(ChartBirthInput(profile))
        guard !Task.isCancelled, owner == AuthService.shared.accountKey,
              profile == ProfileStore.shared.profile, saved == DailyReadingSelectionStore.shared.saved else { return nil }
        return resolve(saved: saved, sun: sun, chart: chart)?.sign
    }
}
