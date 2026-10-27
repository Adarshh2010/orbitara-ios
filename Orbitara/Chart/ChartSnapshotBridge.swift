import Foundation
import OrbitaraCore

extension ChartBirthInput {
    @MainActor init(_ profile: UserProfile) {
        name = profile.name; year = profile.birthYear; month = profile.birthMonth; day = profile.birthDay
        time = profile.birthTime; zone = profile.timeZoneId; latitude = profile.latitude; longitude = profile.longitude
    }
}

enum ChartSnapshotBridge {
    nonisolated static func calculate(_ input: ChartBirthInput) -> ChartSnapshot? {
        guard let year = Int32(input.year), let month = Int32(exactly: input.month), let day = Int32(exactly: input.day),
              let raw = NatalExplorer.shared.chartJson(name: input.name, year: year, month: month, day: day,
                time24: input.time, zoneId: input.zone, latitude: input.latitude.map { KotlinDouble(double: $0) },
                longitude: input.longitude.map { KotlinDouble(double: $0) }) else { return nil }
        return try? JSONDecoder().decode(ChartSnapshot.self, from: Data(raw.utf8))
    }

    static func prepare(_ input: ChartBirthInput) async -> ChartSnapshot? {
        await ChartCacheBridge.shared.load(input, owner: AuthService.shared.accountKey)
    }
}

extension ChartPageModel {
    static func live() -> ChartPageModel {
        ChartPageModel(account: { AuthService.shared.accountKey }, prepare: {
            await ChartSnapshotBridge.prepare(ChartBirthInput($0))
        })
    }
}

struct ChartProfileKey: Equatable {
    let profile: UserProfile
    var owner = AuthService.shared.accountKey
}
