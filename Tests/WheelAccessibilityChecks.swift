import CoreGraphics
import Foundation

@main enum WheelAccessibilityChecks {
    static func main() {
        let sun = WheelBody(name: "Sun", longitude: 70.2, house: 3)
        let moon = WheelBody(name: "Moon", longitude: -1, house: 0)
        let mars = WheelBody(name: "Mars", longitude: 91.2, isRetrograde: true, house: 8)
        let node = WheelBody(name: "Rahu", longitude: 230, isRetrograde: true, house: 13)
        expect(WheelAccessibility.planetLabel(sun) == "Sun in Gemini. 10 degrees. House 3")
        expect(WheelAccessibility.planetLabel(moon) == "Moon in Pisces. 29 degrees")
        expect(WheelAccessibility.planetLabel(mars) == "Mars in Cancer. 1 degree. House 8. Retrograde")
        expect(WheelAccessibility.planetLabel(node, displayName: "North Node") == "North Node in Scorpio. 20 degrees")
        expect(WheelAccessibility.planetLabel(.init(name: "", longitude: 80)) == nil)

        let invalid = [Double.nan, .infinity, -.infinity, 0].map { WheelBody(name: "Sun", longitude: $0) }
        for body in invalid { expect(WheelAccessibility.planetLabel(body) == nil) }
        for angle in ["Ascendant", "DESCENDANT", "Midheaven", "MC", "Imum Coeli", "IC"] {
            expect(WheelAccessibility.planetLabel(.init(name: angle, longitude: 121)) == nil)
        }
        expect(WheelAccessibility.summary(title: "The sky right now", bodies: invalid + [moon]) ==
               "The sky right now. Moon in Pisces.")
        expect(WheelAccessibility.summary(title: "Birth chart wheel", bodies: [sun, moon]) ==
               "Birth chart wheel. Sun in Gemini. Moon in Pisces.")

        // Spoken facts and tap targets use the same validated placements and house availability.
        let bodies = invalid + [sun, moon, mars, node, .init(name: "Ascendant", longitude: 121)]
        for ascendant: Double? in [nil, .nan, .infinity, -.infinity] {
            let wheel = layout(bodies, ascendant: ascendant)
            expect(wheel.ascendant == nil && wheel.firstHouseSign == nil)
            expect(wheel.house(at: CGPoint(x: 160, y: 210)) == nil)
            expect(wheel.placed.map(\.body.name).sorted() == ["Sun", "Moon", "Mars", "Rahu"].sorted())
            for placement in wheel.placed {
                expect(WheelAccessibility.planetLabel(placement.body) != nil)
                expect(placement.glyph.x.isFinite && placement.glyph.y.isFinite)
                expect(wheel.body(at: placement.glyph) == placement.body)
            }
        }
        // Exact zero is a valid Ascendant, unlike a missing/placeholder planet longitude.
        for ascendant in [0.0, -1.0, 121.0, 360.0] {
            let wheel = layout(bodies, ascendant: ascendant)
            expect(wheel.ascendant != nil && wheel.firstHouseSign != nil)
            for house in 1...12 {
                let sign = (wheel.firstHouseSign! + house - 1) % 12
                let point = wheel.point(wheel.radius * 0.5, Double(sign * 30 + 15))
                expect(wheel.house(at: point) == house)
            }
        }
        print("Wheel accessibility checks passed: spoken signs/degrees, unknown houses, node motion, invalid inputs, matching planet targets and all twelve house targets. No app or emulator was launched.")
    }

    private static func layout(_ bodies: [WheelBody], ascendant: Double?) -> WheelLayout {
        WheelLayout(bodies: bodies, ascendant: ascendant, aspects: [], center: CGPoint(x: 160, y: 160), radius: 130)
    }
    private static func expect(_ condition: @autoclosure () -> Bool, file: StaticString = #file, line: UInt = #line) {
        precondition(condition(), "Wheel accessibility check failed", file: file, line: line)
    }
}
