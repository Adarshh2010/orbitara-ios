import SwiftUI

/// One body on the wheel: name, ecliptic longitude, retrograde, and its house when known.
struct WheelBody: Equatable {
    var name: String
    var longitude: Double
    var isRetrograde = false
    var house = 0
}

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
    var ascendant: Double?
    var selected: String?
    var locked: Set<String> = []
    var onPlanetTap: (WheelBody) -> Void = { _ in }
    var onHouseTap: (Int) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealStart: Date?

    var body: some View {
        GeometryReader { geo in
            // Room outside the wheel for the AC and DC labels.
            let layout = WheelLayout(
                bodies: bodies,
                ascendant: ascendant,
                center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2),
                radius: min(geo.size.width, geo.size.height) / 2 / 1.17
            )
            TimelineView(.animation(paused: revealStart == nil)) { timeline in
                Canvas { context, _ in
                    WheelRenderer.draw(
                        in: &context,
                        layout: layout,
                        colors: colorScheme == .dark ? .dark : .light,
                        reveal: reveal(at: timeline.date),
                        selected: selected,
                        locked: locked
                    )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { point in
                if let body = layout.body(at: point) {
                    onPlanetTap(body)
                } else if let house = layout.house(at: point) {
                    onHouseTap(house)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(description)
        .onAppear { if !reduceMotion { revealStart = .now } }
    }

    private func reveal(at date: Date) -> CGFloat {
        guard let start = revealStart else { return 1 }
        let t = date.timeIntervalSince(start) / 1.5
        if t >= 1 {
            DispatchQueue.main.async { revealStart = nil }
            return 1
        }
        // Compose's FastOutSlowInEasing.
        return SkyEasing.cubicBezier(CGFloat(max(t, 0)), 0.4, 0, 0.2, 1)
    }

    private var description: String {
        var text = "Birth chart wheel."
        if let sun = bodies.first(where: { $0.name.lowercased() == "sun" }) {
            text += " Sun in \(ZodiacNames.western[Int(norm360(sun.longitude) / 30) % 12])."
        }
        if let moon = bodies.first(where: { $0.name.lowercased() == "moon" }) {
            text += " Moon in \(ZodiacNames.western[Int(norm360(moon.longitude) / 30) % 12])."
        }
        return text
    }
}

enum ZodiacNames {
    static let western = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]
}

func norm360(_ d: Double) -> Double { ((d.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) }

/// Aspects as the Android app's AspectEngine finds them, conjunctions aside (the wheel does not
/// draw them). To move into the shared Kotlin core with the rest of the chart logic.
enum WheelAspect: CaseIterable {
    case conjunction, sextile, square, trine, opposition

    var angle: Double {
        switch self {
        case .conjunction: 0
        case .sextile: 60
        case .square: 90
        case .trine: 120
        case .opposition: 180
        }
    }

    var maxOrb: Double {
        switch self {
        case .conjunction, .trine, .opposition: 8
        case .sextile: 6
        case .square: 7
        }
    }
}

struct WheelLayout: Equatable {
    struct Placed: Equatable {
        let body: WheelBody
        let longitude: Double
        let displayLongitude: Double
        let glyph: CGPoint
        let hitRadius: CGFloat
    }

    struct Aspect: Equatable {
        let a: String
        let b: String
        let type: WheelAspect
        let orb: Double
    }

    // Proportions, as fractions of the outer radius.
    static let rOuter: CGFloat = 1.00
    static let rZodiacIn: CGFloat = 0.855
    static let rPlanet: CGFloat = 0.745
    static let rDegree: CGFloat = 0.645
    static let rHouseOut: CGFloat = 0.575
    static let rHouseIn: CGFloat = 0.455
    static let rAspect: CGFloat = 0.455
    /// Minimum angular gap between two planet glyphs on the planet ring, in degrees.
    static let minSeparation = 8.4

    let center: CGPoint
    let radius: CGFloat
    let orientation: Double
    let ascendant: Double?
    /// 0...11 sign index of the 1st house, or nil with no ascendant.
    let firstHouseSign: Int?
    let placed: [Placed]
    let aspects: [Aspect]

    init(bodies: [WheelBody], ascendant: Double?, center: CGPoint, radius: CGFloat) {
        self.center = center
        self.radius = radius
        self.ascendant = ascendant.map(norm360)
        orientation = self.ascendant ?? 0
        firstHouseSign = self.ascendant.map { min(max(Int($0 / 30), 0), 11) }

        let chartBodies = bodies.filter {
            $0.longitude.isFinite && $0.longitude != 0 && !["ascendant", "descendant", "midheaven", "mc", "imum coeli", "ic"].contains($0.name.lowercased())
        }
        // Spread crowded glyphs apart, keeping their order: each too-close pair is nudged apart
        // symmetrically until nothing overlaps.
        let sorted = chartBodies.sorted { norm360($0.longitude) < norm360($1.longitude) }
        var pos = sorted.map { norm360($0.longitude) }
        if pos.count > 1 {
            var pass = 0
            var moved = true
            while moved, pass < 80 {
                pass += 1
                moved = false
                for i in pos.indices {
                    let j = (i + 1) % pos.count
                    var gap = pos[j] - pos[i]
                    if j == 0 { gap += 360 }
                    if gap < Self.minSeparation {
                        let push = (Self.minSeparation - gap) / 2 + 0.05
                        pos[i] -= push
                        pos[j] += push
                        moved = true
                    }
                }
            }
        }
        let orientation = self.orientation
        func point(_ r: CGFloat, _ longitude: Double) -> CGPoint {
            let a = (180 - (longitude - orientation)) * .pi / 180
            return CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
        }
        placed = sorted.enumerated().map { i, body in
            Placed(body: body, longitude: norm360(body.longitude), displayLongitude: pos[i], glyph: point(radius * Self.rPlanet, pos[i]), hitRadius: radius * 0.075)
        }

        var found: [Aspect] = []
        let named = chartBodies.filter { !$0.name.isEmpty }
        for i in named.indices {
            for j in (i + 1) ..< named.count {
                let p1 = named[i], p2 = named[j]
                var diff = abs(p1.longitude - p2.longitude)
                if diff > 180 { diff = 360 - diff }
                for type in WheelAspect.allCases {
                    let orb = abs(diff - type.angle)
                    if orb <= type.maxOrb {
                        let pair = Set([p1.name.lowercased(), p2.name.lowercased()])
                        if type != .conjunction, pair != ["rahu", "ketu"] {
                            found.append(Aspect(a: p1.name, b: p2.name, type: type, orb: orb))
                        }
                        break
                    }
                }
            }
        }
        aspects = found.sorted { $0.orb < $1.orb }
    }

    /// Screen angle (radians) for an ecliptic longitude.
    func angle(_ longitude: Double) -> Double { (180 - (longitude - orientation)) * .pi / 180 }

    func point(_ r: CGFloat, _ longitude: Double) -> CGPoint {
        let a = angle(longitude)
        return CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
    }

    /// The planet under a tap, if any.
    func body(at p: CGPoint) -> WheelBody? {
        placed
            .map { ($0, ($0.glyph.x - p.x) * ($0.glyph.x - p.x) + ($0.glyph.y - p.y) * ($0.glyph.y - p.y)) }
            .filter { $0.1 <= $0.0.hitRadius * $0.0.hitRadius }
            .min { $0.1 < $1.1 }?
            .0.body
    }

    /// The house (1...12) under a tap in the house ring, if any.
    func house(at p: CGPoint) -> Int? {
        guard let first = firstHouseSign else { return nil }
        let dx = p.x - center.x
        let dy = p.y - center.y
        let r = (dx * dx + dy * dy).squareRoot() / radius
        guard r >= Self.rHouseIn * 0.6, r <= Self.rHouseOut else { return nil }
        let screenDeg = atan2(Double(dy), Double(dx)) * 180 / .pi
        let longitude = norm360(180 - screenDeg + orientation)
        let sign = min(max(Int(longitude / 30), 0), 11)
        return ((sign - first + 12) % 12) + 1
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
    private static let signGlyphs = ["♈", "♉", "♊", "♋", "♌", "♍", "♎", "♏", "♐", "♑", "♒", "♓"].map { $0 + "\u{FE0E}" }

    /// Text presentation of a planet glyph (never the emoji form).
    static func glyph(for name: String) -> String {
        let g = switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "sun": "☉"
        case "moon": "☽"
        case "mercury": "☿"
        case "venus": "♀"
        case "mars": "♂"
        case "jupiter": "♃"
        case "saturn": "♄"
        case "uranus": "♅"
        case "neptune": "♆"
        case "pluto": "♇"
        case "rahu", "north node": "☊"
        case "ketu", "south node": "☋"
        default: "•"
        }
        return g + "\u{FE0E}"
    }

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
                let tight = min(max(1 - aspect.orb / aspect.type.maxOrb, 0.15), 1)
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
