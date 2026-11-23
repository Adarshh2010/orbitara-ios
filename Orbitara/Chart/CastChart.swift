import Foundation

/// Legacy chart consumers use the same shared missing-input rules as the chart explorer.
nonisolated struct CastChart: Equatable, Sendable {
    let bodies: [WheelBody]
    let aspects: [WheelLayout.Aspect]
    let ascendant: Double?
    let sun: String
    let moon: String
    let rising: String?
    let timeUnknown: Bool
    let birthNote: String?

    init(_ snapshot: ChartSnapshot) {
        bodies = snapshot.planets.map { WheelBody(name: $0.name, longitude: $0.longitude, isRetrograde: $0.retrograde, house: $0.house ?? 0) }
        aspects = snapshot.wheelLines
        ascendant = snapshot.ascendant; sun = snapshot.sun; moon = snapshot.moon ?? "—"
        rising = snapshot.rising; timeUnknown = snapshot.timeUnknown; birthNote = snapshot.note
    }
}
