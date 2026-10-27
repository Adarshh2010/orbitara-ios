import CoreGraphics
import CoreText
import Foundation

/// The existing native wheel layout, drawn as PDF paths/text rather than a screenshot.
nonisolated enum VectorNatalWheel {
    static func draw(_ context: CGContext, layout: WheelLayout, stock: StudioCatalog.Stock, font: CTFont) {
        let r = layout.radius, hair = r * 0.0055
        let ink = ArtifactColor.make(stock.ink), subtle = ArtifactColor.make(stock.subtle)
        let accent = ArtifactColor.make(stock.accent), faint = ArtifactColor.make(stock.subtle, alpha: 0.3)
        typealias L = WheelLayout
        func line(_ a: CGPoint, _ b: CGPoint, _ color: CGColor, width: CGFloat = 0) {
            context.setStrokeColor(color); context.setLineWidth(width == 0 ? hair : width)
            context.move(to: a); context.addLine(to: b); context.strokePath()
        }
        func segment(_ radius1: CGFloat, _ longitude1: Double, _ radius2: CGFloat, _ longitude2: Double, _ color: CGColor, width: CGFloat = 0) {
            line(layout.point(r * radius1, longitude1), layout.point(r * radius2, longitude2), color, width: width)
        }
        func circle(_ radius: CGFloat, _ color: CGColor) {
            context.setStrokeColor(color); context.setLineWidth(hair)
            context.strokeEllipse(in: CGRect(x: layout.center.x - r * radius, y: layout.center.y - r * radius, width: r * radius * 2, height: r * radius * 2))
        }
        func text(_ words: String, at point: CGPoint, size: CGFloat, color: CGColor, glyph: Bool = false) {
            let face = glyph ? CTFontCreateUIFontForLanguage(.system, size, nil)! : CTFontCreateCopyWithAttributes(font, size, nil, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): face,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            context.saveGState(); context.translateBy(x: point.x - width / 2, y: point.y + (ascent - descent) / 2)
            context.scaleBy(x: 1, y: -1); context.textMatrix = .identity; context.textPosition = .zero
            CTLineDraw(line, context); context.restoreGState()
        }
        context.saveGState()
        defer { context.restoreGState() }
        for radius in [L.rOuter, L.rZodiacIn, L.rHouseOut, L.rHouseIn] { circle(radius, radius == L.rHouseOut ? faint : subtle) }
        for degree in 0..<360 {
            let length: CGFloat = degree % 10 == 0 ? 0.05 : degree % 5 == 0 ? 0.032 : 0.016
            segment(L.rZodiacIn, Double(degree), L.rZodiacIn + length, Double(degree), degree % 10 == 0 ? subtle : faint, width: hair * 0.8)
        }
        let elements = stock.isLight ? ["#A4502F", "#5E6E36", "#3F6592", "#2F6E73"] : ["#D9896C", "#A9B77F", "#9DB6D6", "#86B3B8"]
        for sign in 0..<12 {
            segment(L.rZodiacIn, Double(sign * 30), L.rOuter, Double(sign * 30), subtle)
            text(NatalGlyphs.signs[sign], at: layout.point(r * 0.9375, Double(sign * 30 + 15)), size: r * 0.082, color: ArtifactColor.make(elements[sign % 4]), glyph: true)
        }
        if let first = layout.firstHouseSign {
            for house in 0..<12 {
                let cusp = Double((first + house) % 12 * 30)
                segment(L.rHouseIn, cusp, L.rHouseOut, cusp, faint)
                text(String(house + 1), at: layout.point(r * 0.515, cusp + 15), size: r * 0.05, color: subtle)
            }
            if let ascendant = layout.ascendant {
                for (longitude, title) in [(ascendant, "AC"), (ascendant + 180, "DC")] {
                    segment(L.rHouseIn, longitude, 1.06, longitude, accent, width: hair * 2.4)
                    text(title, at: layout.point(r * 1.12, longitude), size: r * 0.042, color: accent)
                }
            }
        }
        let byName = Dictionary(layout.placed.map { ($0.body.name, $0) }, uniquingKeysWith: { first, _ in first })
        for aspect in layout.aspects {
            guard let a = byName[aspect.a], let b = byName[aspect.b] else { continue }
            let tight = min(max(1 - aspect.orb / aspect.type.maxOrb, 0.15), 1)
            let blue = aspect.type == .trine || aspect.type == .sextile
            let color = ArtifactColor.make(blue ? (stock.isLight ? "#3F6BA3" : "#7EA6D6") : (stock.isLight ? "#A8463B" : "#D9786C"), alpha: (70 + 150 * tight) / 255)
            context.setLineDash(phase: 0, lengths: aspect.type == .sextile ? [r * 0.02, r * 0.014] : [])
            segment(L.rAspect, a.longitude, L.rAspect, b.longitude, color, width: hair * (0.8 + 1.8 * tight))
        }
        context.setLineDash(phase: 0, lengths: [])
        for planet in layout.placed {
            segment(L.rZodiacIn, planet.longitude, L.rZodiacIn - 0.035, planet.longitude, ink, width: hair * 2.2)
            segment(L.rZodiacIn - 0.035, planet.longitude, L.rPlanet + 0.055, planet.displayLongitude, subtle)
            let point = layout.point(r * L.rAspect, planet.longitude), dot = r * 0.009
            context.setFillColor(ink); context.fillEllipse(in: CGRect(x: point.x - dot, y: point.y - dot, width: dot * 2, height: dot * 2))
            text(NatalGlyphs.glyph(for: planet.body.name), at: planet.glyph, size: r * 0.092, color: ink, glyph: true)
            let degree = Int(planet.longitude.truncatingRemainder(dividingBy: 30))
            let retrograde = planet.body.isRetrograde && !["rahu", "ketu"].contains(planet.body.name.lowercased())
            text("\(degree)°" + (retrograde ? " ℞" : ""), at: layout.point(r * L.rDegree, planet.displayLongitude), size: r * 0.04, color: subtle)
        }
    }
}
