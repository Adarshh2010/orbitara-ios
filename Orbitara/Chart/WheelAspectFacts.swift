import Foundation

/// Validate drawing metadata without classifying angles or duplicating the engine's orb rules.
nonisolated enum WheelAspectFacts {
    static func lines(_ facts: [ChartSnapshot.WheelAspectFact]) -> [WheelLayout.Aspect] {
        facts.compactMap { fact in
            guard let kind = WheelAspect(rawValue: fact.kind),
                  !fact.first.isEmpty, !fact.second.isEmpty, fact.first != fact.second,
                  fact.orb.isFinite, fact.orb >= 0,
                  fact.maxOrb.isFinite, fact.maxOrb > 0, fact.orb <= fact.maxOrb else { return nil }
            return WheelLayout.Aspect(a: fact.first, b: fact.second, type: kind, orb: fact.orb, maxOrb: fact.maxOrb)
        }
    }
}

extension ChartSnapshot {
    nonisolated var wheelLines: [WheelLayout.Aspect] { WheelAspectFacts.lines(wheelAspects ?? []) }
}
