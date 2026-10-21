import Foundation

/// Which constellation each page shows, so the app does not open on the same sky every time
/// (Android: ui/components/sky/SkyRotation.kt, the same rules).
///
/// Today shows the reader's own sign the first time an account opens it on this device, because
/// that first sky should be theirs. From the next launch on, every page with a decorative sky
/// draws one at random from the eighteen engraved plates. A draw holds for the whole launch
/// (switching tabs never changes it), no two pages show the same plate in one launch, and a page
/// does not repeat any of its last three plates.
enum SkyRotation {
    /// The foot of a page stays quiet: the six non-zodiac companions.
    static let companions: [SkyPlate] = [.cygnus, .pegasus, .argo, .cassiopeia, .draco, .orion]

    private static let recentCount = 3
    private static let todaySlot = "today"
    private static let defaults = UserDefaults.standard
    private static var picks: [String: SkyPlate] = [:]
    private static var used: Set<SkyPlate> = []

    /// Today's top plate: the reader's sign on an account's first open here, then a fresh draw.
    static func today(sign: SkyPlate?) -> SkyPlate {
        if let pick = picks[todaySlot] { return pick }
        let shownKey = "orbitara.sky.signShown.\(accountKey)"
        if !defaults.bool(forKey: shownKey) {
            guard let sign else { return .orion }
            defaults.set(true, forKey: shownKey)
            remember(slot: todaySlot, plate: sign)
            return keep(slot: todaySlot, plate: sign)
        }
        return draw(slot: todaySlot, pool: SkyPlate.allCases)
    }

    /// A random plate for [slot], fixed for this launch.
    static func forSlot(_ slot: String, pool: [SkyPlate] = SkyPlate.allCases) -> SkyPlate {
        picks[slot] ?? draw(slot: slot, pool: pool)
    }

    /// The next account to sign in sees its own sign first again.
    static func onSignedOut() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("orbitara.sky.signShown.") {
            defaults.removeObject(forKey: key)
        }
        picks[todaySlot] = nil
    }

    private static func draw(slot: String, pool: [SkyPlate]) -> SkyPlate {
        let recent = recentOf(slot)
        var candidates = pool.filter { !recent.contains($0.rawValue) && !used.contains($0) }
        if candidates.isEmpty { candidates = pool.filter { !recent.contains($0.rawValue) } }
        if candidates.isEmpty { candidates = pool }
        let choice = candidates.randomElement() ?? .orion
        remember(slot: slot, plate: choice)
        return keep(slot: slot, plate: choice)
    }

    private static func keep(slot: String, plate: SkyPlate) -> SkyPlate {
        picks[slot] = plate
        used.insert(plate)
        return plate
    }

    private static func recentOf(_ slot: String) -> [String] {
        (defaults.string(forKey: "orbitara.sky.recent.\(slot)") ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }

    private static func remember(slot: String, plate: SkyPlate) {
        let recent = ([plate.rawValue] + recentOf(slot).filter { $0 != plate.rawValue }).prefix(recentCount)
        defaults.set(recent.joined(separator: ","), forKey: "orbitara.sky.recent.\(slot)")
    }

    /// The Firebase account (anonymous included), or "local" before there is one, as on Android.
    private static var accountKey: String { AuthService.shared.accountKey }
}
