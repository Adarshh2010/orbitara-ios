import CoreGraphics
import Foundation

@main enum WheelAspectChecks {
    static func main() throws {
        let bytes = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let chart = try JSONDecoder().decode(ChartSnapshot.self, from: bytes)
        let facts = chart.wheelAspects!
        let lines = chart.wheelLines
        expect(!facts.isEmpty && lines.count == facts.count)
        for (fact, line) in zip(facts, lines) {
            expect(line.a == fact.first && line.b == fact.second)
            expect(line.type.rawValue == fact.kind && line.orb == fact.orb && line.maxOrb == fact.maxOrb)
        }
        let cast = CastChart(chart)
        expect(cast.aspects == lines)
        let layout = WheelLayout(bodies: cast.bodies, ascendant: cast.ascendant, aspects: lines,
            center: CGPoint(x: 160, y: 160), radius: 130)
        expect(layout.aspects == lines)
        let names = Set(layout.placed.map(\.body.name))
        expect(lines.allSatisfy { names.contains($0.a) && names.contains($0.b) })
        let withoutFacts = WheelLayout(bodies: cast.bodies, ascendant: cast.ascendant, aspects: [],
            center: CGPoint(x: 160, y: 160), radius: 130)
        expect(withoutFacts.aspects.isEmpty, "Geometry must not classify aspects itself")

        var legacy = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        legacy.removeValue(forKey: "wheelAspects")
        let old = try JSONDecoder().decode(ChartSnapshot.self, from: JSONSerialization.data(withJSONObject: legacy))
        expect(old.wheelAspects == nil && old.wheelLines.isEmpty && old.planets == chart.planets)

        func fact(_ kind: String = "sextile", orb: Double = 1, limit: Double = 6,
                  first: String = "Sun", second: String = "Moon") -> ChartSnapshot.WheelAspectFact {
            .init(first: first, second: second, kind: kind, orb: orb, maxOrb: limit)
        }
        for invalid in [fact("conjunction"), fact("unknown"), fact(orb: -1), fact(orb: .nan),
            fact(orb: .infinity), fact(limit: 0), fact(limit: .nan), fact(limit: .infinity),
            fact(orb: 7), fact(first: ""), fact(second: "Sun")] {
            expect(WheelAspectFacts.lines([invalid]).isEmpty)
        }
        // Rendering must preserve a future shared orb change instead of overriding it locally.
        let changed = WheelAspectFacts.lines([fact(orb: 8, limit: 9)]).single
        expect(changed?.orb == 8 && changed?.maxOrb == 9 && changed?.type == .sextile)
        print("Wheel aspect checks passed: real shared facts, current chart projection, all line metadata, malformed inputs, legacy decoding and no local classification. No app, purchase or emulator was launched.")
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String = "Wheel aspect check failed",
                               file: StaticString = #file, line: UInt = #line) {
        precondition(condition(), message, file: file, line: line)
    }
}

private extension Array {
    var single: Element? { count == 1 ? first : nil }
}
