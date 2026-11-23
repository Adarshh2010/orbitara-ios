import Foundation
import OrbitaraCore

enum SkyLiveBridge {
    static var input: SkyLiveInput {
        let profile = ProfileStore.shared.profile
        return SkyLiveInput(latitude: profile?.latitude, longitude: profile?.longitude, zoneId: TimeZone.current.identifier)
    }
    static let shared: SkyLiveStore = {
        let driver = SkyActivityDriver()
        let store = SkyLiveStore(client: driver, account: { AuthService.shared.accountKey }, input: { input }, prepare: { target, input, now, end in
        await Task.detached(priority: .userInitiated) {
            guard let raw = SkyLivePolicy.shared.snapshotJson(target: target, latitude: input.latitude.map { KotlinDouble(double: $0) },
                longitude: input.longitude.map { KotlinDouble(double: $0) }, zoneId: input.zoneId, now: SkyLiveSnapshot.milliseconds(now), until: SkyLiveSnapshot.milliseconds(end)) else { return nil as SkyLiveSnapshot? }
            return try? JSONDecoder().decode(SkyLiveSnapshot.self, from: Data(raw.utf8))
        }.value
        })
        driver.changed = { [weak store] in store?.sync() }
        driver.authorizationChanged = { [weak store] enabled in store?.sync(authorization: enabled) }
        driver.observe()
        return store
    }()
}

struct SkyLiveRefreshKey: Equatable {
    let owner: String
    let input: SkyLiveInput
    let foreground: Bool
}
