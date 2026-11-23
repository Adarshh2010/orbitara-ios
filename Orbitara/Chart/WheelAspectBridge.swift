import Foundation
import OrbitaraCore

/// Current-sky facts for Welcome, calculated once alongside its ephemeris positions.
enum WheelAspectBridge {
    nonisolated static func current(_ bodies: [WheelBody]) -> [WheelLayout.Aspect] {
        let plotted = bodies.filter(\.isPlottable)
        guard let raw = WheelAspects.shared.currentJson(names: plotted.map(\.name),
                longitudes: plotted.map { KotlinDouble(double: $0.longitude) }),
              let facts = try? JSONDecoder().decode([ChartSnapshot.WheelAspectFact].self, from: Data(raw.utf8)) else { return [] }
        return WheelAspectFacts.lines(facts)
    }
}
