import SwiftUI

/// The Orbitara natal wheel (Android: utils/NatalWheelRenderer.kt and ui/natal/NatalChartWheel.kt).
///
/// The conventions a serious astrologer expects: Ascendant on the left, signs counter-clockwise;
/// an outer zodiac band with a glyph per sign and a ruler of 1°, 5° and 10° ticks; whole-sign
/// houses from the rising sign with the horizon as the one bold axis; each planet as a glyph with
/// its degree, on a leader to its exact tick so a crowded stellium spreads out without losing
/// precision; aspect lines in the centre, blue for trines and sextiles, red for squares and
/// oppositions, thicker when tighter.
struct NatalWheel: View {
    let bodies: [WheelBody]
    var aspects: [WheelLayout.Aspect] = []
    var accessibilityTitle = "Birth chart wheel"
    var ascendant: Double?
    var selected: String?
    var locked: Set<String> = []
    var lockedHouses: Set<Int> = []
    var onPlanetTap: ((WheelBody) -> Void)?
    var onHouseTap: ((Int) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealStart: Date?

    var body: some View {
        GeometryReader { geo in
            // Room outside the wheel for the AC and DC labels.
            let layout = WheelLayout(
                bodies: bodies,
                ascendant: ascendant,
                aspects: aspects,
                center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2),
                radius: min(geo.size.width, geo.size.height) / 2 / 1.17
            )
            artwork(layout)
                .accessibilityRepresentation { accessibleWheel(layout) }
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { revealStart = reduceMotion ? nil : .now }
        .onChange(of: reduceMotion) { if reduceMotion { revealStart = nil } }
        .onDisappear { revealStart = nil }
    }

    @ViewBuilder private func artwork(_ layout: WheelLayout) -> some View {
        let canvas = TimelineView(.animation(paused: revealStart == nil || reduceMotion)) { timeline in
            Canvas { context, _ in
                WheelRenderer.draw(in: &context, layout: layout,
                    colors: colorScheme == .dark ? .dark : .light,
                    reveal: reveal(at: timeline.date), selected: selected, locked: locked)
            }
        }
        if onPlanetTap != nil || onHouseTap != nil {
            canvas
                .contentShape(Rectangle())
                .onTapGesture { point in
                    if let body = layout.body(at: point), let onPlanetTap {
                        onPlanetTap(body)
                    } else if let house = layout.house(at: point), let onHouseTap {
                        onHouseTap(house)
                    }
                }
        } else {
            canvas
        }
    }

    @ViewBuilder private func accessibleWheel(_ layout: WheelLayout) -> some View {
        let summary = WheelAccessibility.summary(title: accessibilityTitle, bodies: bodies)
        if onPlanetTap != nil || onHouseTap != nil {
            VStack {
                Text(summary)
                if let onPlanetTap {
                    ForEach(Array(layout.placed.enumerated()), id: \.offset) { _, placement in
                        if let label = WheelAccessibility.planetLabel(placement.body,
                            displayName: WesternSky.displayName(placement.body.name)) {
                            Button(label) { onPlanetTap(placement.body) }
                                .accessibilityValue(locked.contains(placement.body.name) ? "Full reading requires Pro or a birth chart purchase" : "")
                                .accessibilityAddTraits(selected?.lowercased() == placement.body.name.lowercased() ? .isSelected : [])
                                .accessibilityHint("Read this placement")
                        }
                    }
                }
                if let onHouseTap, layout.firstHouseSign != nil {
                    ForEach(1...12, id: \.self) { house in
                        Button("House \(house)") { onHouseTap(house) }
                            .accessibilityValue(lockedHouses.contains(house) ? "Full reading requires Pro or a birth chart purchase" : "")
                            .accessibilityHint("Read this house")
                    }
                }
            }
            .accessibilityElement(children: .contain)
        } else {
            Text(summary)
        }
    }

    private func reveal(at date: Date) -> CGFloat {
        guard !reduceMotion, let start = revealStart else { return 1 }
        let t = date.timeIntervalSince(start) / 1.5
        if t >= 1 {
            DispatchQueue.main.async { if revealStart == start { revealStart = nil } }
            return 1
        }
        // Compose's FastOutSlowInEasing.
        return SkyEasing.cubicBezier(CGFloat(max(t, 0)), 0.4, 0, 0.2, 1)
    }
}

/// The wheel's own ink, as the Android renderer defines it for night and day.
struct WheelColors {
    let ink: Color, subtle: Color, faint: Color, accent: Color
    let fire: Color, earth: Color, air: Color, water: Color
    let harmonious: Color, tense: Color, bandFill: Color, selectedFill: Color

    private static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255).opacity(alpha)
    }

    static let dark = WheelColors(
        ink: rgb(0xF1EADD), subtle: rgb(0xA79F92), faint: rgb(0xEDE3D0, 0x33 / 255), accent: rgb(0xC8A96E),
        fire: rgb(0xD9896C), earth: rgb(0xA9B77F), air: rgb(0x9DB6D6), water: rgb(0x86B3B8),
        harmonious: rgb(0x7EA6D6), tense: rgb(0xD9786C), bandFill: rgb(0xEDE3D0, 0x14 / 255), selectedFill: rgb(0xC8A96E, 0x33 / 255)
    )

    static let light = WheelColors(
        ink: rgb(0x1C1917), subtle: rgb(0x6B6356), faint: rgb(0x1C1917, 0x2A / 255), accent: rgb(0x8A6A25),
        fire: rgb(0xA4502F), earth: rgb(0x5E6E36), air: rgb(0x3F6592), water: rgb(0x2F6E73),
        harmonious: rgb(0x3F6BA3), tense: rgb(0xA8463B), bandFill: rgb(0x1C1917, 0x0F / 255), selectedFill: rgb(0x8A6A25, 0x2A / 255)
    )

    func element(_ sign: Int) -> Color {
        switch sign % 4 {
        case 0: fire
        case 1: earth
        case 2: air
        default: water
        }
    }
}

enum WheelRenderer {
    private static let signGlyphs = NatalGlyphs.signs
    static func glyph(for name: String) -> String { NatalGlyphs.glyph(for: name) }

    static func draw(in context: inout GraphicsContext, layout: WheelLayout, colors: WheelColors, reveal: CGFloat, selected: String?, locked: Set<String>) {
        let R = layout.radius
        let c = layout.center
        let t = min(max(reveal, 0), 1)
        func stage(_ from: CGFloat, _ to: CGFloat) -> CGFloat { min(max((t - from) / (to - from), 0), 1) }
        let ringsT = stage(0, 0.45)
        let signsT = stage(0.15, 0.55)
        let bodiesT = stage(0.35, 0.85)
        let aspectsT = stage(0.6, 1)
        let hair = R * 0.0055
        typealias L = WheelLayout

        func segment(_ r1: CGFloat, _ l1: Double, _ r2: CGFloat, _ l2: Double) -> Path {
            var p = Path()
            p.move(to: layout.point(r1, l1))
            p.addLine(to: layout.point(r2, l2))
            return p
        }
        func label(_ text: String, at point: CGPoint, size: CGFloat, color: Color, face: OrbitaraFace? = nil, weight: OrbitaraWeight = .regular, tracking: CGFloat = 0) {
            let font: Font = face.map { Font(OrbitaraFont.uiFont($0, weight, size: size)) } ?? .system(size: size)
            context.draw(Text(text).font(font).tracking(tracking).foregroundStyle(color), at: point, anchor: .center)
        }

        // Zodiac band fill, alternating very softly.
        for s in stride(from: 0, to: 12, by: 2) {
            let startDeg = 180 - (Double(s) * 30 - layout.orientation)
            let sweep = -30 * Double(ringsT)
            var band = Path()
            band.addArc(center: c, radius: R * L.rOuter, startAngle: .degrees(startDeg), endAngle: .degrees(startDeg + sweep), clockwise: true)
            band.addArc(center: c, radius: R * L.rZodiacIn, startAngle: .degrees(startDeg + sweep), endAngle: .degrees(startDeg), clockwise: false)
            band.closeSubpath()
            context.fill(band, with: .color(colors.bandFill))
        }

        // Rings, drawn in as sweeps.
        for (r, color) in [(L.rOuter, colors.subtle), (L.rZodiacIn, colors.subtle), (L.rHouseOut, colors.faint), (L.rHouseIn, colors.subtle)] {
            var ring = Path()
            ring.addArc(center: c, radius: R * r, startAngle: .degrees(180), endAngle: .degrees(180 + 360 * Double(ringsT)), clockwise: false)
            context.stroke(ring, with: .color(color), lineWidth: hair)
        }

        // Degree ruler on the inner edge of the band, and sign boundaries across it.
        if ringsT > 0 {
            for d in 0 ..< Int(360 * ringsT) {
                let len: CGFloat = d % 10 == 0 ? 0.050 : d % 5 == 0 ? 0.032 : 0.016
                let alpha: Double = d % 30 == 0 ? 1 : d % 10 == 0 ? 190 / 255 : 120 / 255
                context.stroke(segment(R * L.rZodiacIn, Double(d), R * (L.rZodiacIn + len), Double(d)), with: .color(colors.subtle.opacity(alpha)), lineWidth: hair * 0.8)
            }
            for s in 0 ..< 12 {
                context.stroke(segment(R * L.rZodiacIn, Double(s) * 30, R * L.rOuter, Double(s) * 30), with: .color(colors.subtle), lineWidth: hair)
            }
        }

        // Sign glyphs.
        if signsT > 0 {
            for s in 0 ..< 12 {
                let p = layout.point(R * ((L.rOuter + L.rZodiacIn) / 2 + 0.01), Double(s) * 30 + 15)
                label(signGlyphs[s], at: p, size: R * 0.082, color: colors.element(s).opacity(signsT))
            }
        }

        // Houses (whole-sign), numbers and the horizon.
        if let first = layout.firstHouseSign, ringsT > 0 {
            for h in 0 ..< 12 {
                let cusp = Double((first + h) % 12) * 30
                context.stroke(segment(R * L.rHouseIn, cusp, R * L.rZodiacIn, cusp), with: .color(colors.faint), lineWidth: hair)
                label("\(h + 1)", at: layout.point(R * ((L.rHouseIn + L.rHouseOut) / 2), cusp + 15), size: R * 0.050, color: colors.subtle.opacity(Double(signsT) * 230 / 255), face: .sans)
            }
            if let asc = layout.ascendant {
                for lon in [asc, asc + 180] {
                    context.stroke(segment(R * L.rHouseIn, lon, R * 1.06, lon), with: .color(colors.accent.opacity(ringsT)), lineWidth: hair * 2.4)
                }
                label("AC", at: layout.point(R * 1.12, asc), size: R * 0.042, color: colors.accent.opacity(signsT), face: .sans, weight: .bold, tracking: R * 0.042 * 0.08)
                label("DC", at: layout.point(R * 1.12, asc + 180), size: R * 0.042, color: colors.accent.opacity(signsT), face: .sans, weight: .bold, tracking: R * 0.042 * 0.08)
            }
        }

        // Aspect web.
        if aspectsT > 0 {
            let byName = Dictionary(layout.placed.map { ($0.body.name, $0) }, uniquingKeysWith: { a, _ in a })
            for aspect in layout.aspects {
                guard let pa = byName[aspect.a], let pb = byName[aspect.b] else { continue }
                let tight = min(max(1 - aspect.orb / aspect.maxOrb, 0.15), 1)
                let harmonious = aspect.type == .trine || aspect.type == .sextile
                let involved = selected == nil || selected?.lowercased() == aspect.a.lowercased() || selected?.lowercased() == aspect.b.lowercased()
                let alpha = (involved ? 70 + 150 * tight : 22) * Double(aspectsT) / 255
                let style = StrokeStyle(lineWidth: hair * (0.8 + 1.8 * tight), dash: aspect.type == .sextile ? [R * 0.02, R * 0.014] : [])
                context.stroke(segment(R * L.rAspect, pa.longitude, R * L.rAspect, pb.longitude), with: .color((harmonious ? colors.harmonious : colors.tense).opacity(alpha)), style: style)
            }
        }

        // Planets.
        if bodiesT > 0 {
            let n = max(layout.placed.count, 1)
            for (i, pb) in layout.placed.enumerated() {
                let local = min(max((bodiesT * CGFloat(n + 3) - CGFloat(i)) / 4, 0), 1)
                guard local > 0 else { continue }
                let isSelected = selected?.lowercased() == pb.body.name.lowercased()
                let dim = selected != nil && !isSelected
                // Exact position: a bold tick on the ruler and a dot on the aspect ring.
                context.stroke(segment(R * L.rZodiacIn, pb.longitude, R * (L.rZodiacIn - 0.035), pb.longitude), with: .color(colors.ink.opacity(local)), lineWidth: hair * 2.2)
                let dot = layout.point(R * L.rAspect, pb.longitude)
                let dr = R * 0.009
                context.fill(Path(ellipseIn: CGRect(x: dot.x - dr, y: dot.y - dr, width: dr * 2, height: dr * 2)), with: .color(colors.ink.opacity(local * 0.9)))
                // Leader from the exact tick to the displaced glyph.
                var leader = Path()
                leader.move(to: layout.point(R * (L.rZodiacIn - 0.035), pb.longitude))
                leader.addLine(to: layout.point(R * (L.rPlanet + 0.055), pb.displayLongitude))
                context.stroke(leader, with: .color(colors.subtle.opacity(local * 0.7)), lineWidth: hair)
                if isSelected {
                    let sr = R * 0.072
                    let ring = Path(ellipseIn: CGRect(x: pb.glyph.x - sr, y: pb.glyph.y - sr, width: sr * 2, height: sr * 2))
                    context.fill(ring, with: .color(colors.selectedFill))
                    context.stroke(ring, with: .color(colors.accent), lineWidth: hair * 1.6)
                }
                let glyphAlpha = dim ? local * 0.45 : local
                label(glyph(for: pb.body.name), at: pb.glyph, size: R * 0.092, color: (isSelected ? colors.accent : colors.ink).opacity(glyphAlpha))
                // Degree within the sign, and retrograde, under the glyph.
                let within = Int(((pb.longitude.truncatingRemainder(dividingBy: 30)) + 30).truncatingRemainder(dividingBy: 30))
                var degree = "\(within)°"
                if pb.body.isRetrograde, !["rahu", "ketu"].contains(pb.body.name.lowercased()) { degree += " ℞" }
                label(degree, at: layout.point(R * L.rDegree, pb.displayLongitude), size: R * 0.040, color: colors.subtle.opacity(glyphAlpha), face: .sans)
                if locked.contains(pb.body.name) {
                    let a = layout.angle(pb.displayLongitude)
                    let lp = CGPoint(x: pb.glyph.x + R * 0.062 * cos(a - 0.9), y: pb.glyph.y + R * 0.062 * sin(a - 0.9))
                    let lr = R * 0.011
                    context.fill(Path(ellipseIn: CGRect(x: lp.x - lr, y: lp.y - lr, width: lr * 2, height: lr * 2)), with: .color(colors.accent.opacity(local * 0.85)))
                }
            }
        }
    }
}
