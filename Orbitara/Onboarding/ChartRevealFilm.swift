import SwiftUI
import UIKit

// The birth-chart reveal (Android: ui/onboarding/ChartRevealFilm.kt and ChartRevealCanvas.kt).
// Plays Coordinates → Days → Turn → Horizon → Resolve on one instrument, computing every number
// from the real birth moment, then hands over to the Big Three.
//
// One gold hairline is never replaced, only reshaped: the rule under the birth details, the birth
// latitude on the globe, the day-count line, the sidereal dial, the ecliptic and the zodiac ring.
// Every shape indexes its points the same way, so a morph is a per-point interpolation.

// MARK: - Timing and easing

enum RevealStage: Int, CaseIterable {
    case coordinates, days, turn, horizon, resolve

    func durationMs(knownTime: Bool) -> Double {
        switch self {
        case .coordinates: 4000
        case .days: 5000
        case .turn: knownTime ? 5000 : 3200
        case .horizon: knownTime ? 5500 : 4400
        case .resolve: 5500
        }
    }

    static func totalMs(knownTime: Bool) -> Double { allCases.reduce(0) { $0 + $1.durationMs(knownTime: knownTime) } }

    /// The stage on screen and the milliseconds into it; past the end, the resolved last frame.
    static func at(_ elapsed: Double, knownTime: Bool) -> (RevealStage, Double) {
        var left = elapsed
        for stage in allCases {
            let d = stage.durationMs(knownTime: knownTime)
            if left < d { return (stage, max(left, 0)) }
            left -= d
        }
        return (.resolve, RevealStage.resolve.durationMs(knownTime: knownTime))
    }
}

enum RevealMotion {
    static let globeStartMs = 1800.0
    static let globeMs = 1800.0
    static let skipVisibleAfter = 1.5

    static func window(_ ms: Double, _ start: Double, _ duration: Double) -> Double { min(max((ms - start) / duration, 0), 1) }
    /// Material's FastOutSlowIn, as Android draws it.
    static func ease(_ x: Double) -> Double { bezier(0.4, 0, 0.2, 1, min(max(x, 0), 1)) }
    /// LinearOutSlowIn.
    static func easeOut(_ x: Double) -> Double { bezier(0, 0, 0.2, 1, min(max(x, 0), 1)) }
    /// The only overshoot in the film: 1.00 → 1.02 → 1.00.
    static func settle(_ x: Double) -> Double { x <= 0 || x >= 1 ? 1 : 1 + 0.02 * sin(.pi * x) }
    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    private static func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func coord(_ u: Double, _ p1: Double, _ p2: Double) -> Double { 3 * (1 - u) * (1 - u) * u * p1 + 3 * (1 - u) * u * u * p2 + u * u * u }
        var lo = 0.0, hi = 1.0, u = x
        for _ in 0 ..< 24 {
            u = (lo + hi) / 2
            if coord(u, x1, x2) < x { lo = u } else { hi = u }
        }
        return coord(u, y1, y2)
    }
}

// MARK: - Geometry

private let hairlinePoints = 181
let revealRingFactor: CGFloat = 0.80
private let eclipticSquash: CGFloat = 0.42

/// A point on the ecliptic ring. Longitude increases counter-clockwise and `rotation` sits at nine
/// o'clock: the chart-wheel convention, with the eastern horizon on the left.
func revealRingPoint(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ longitude: Double, _ rotation: Double) -> CGPoint {
    let a = (180 - (longitude - rotation)) * .pi / 180
    return CGPoint(x: c.x + rx * cos(a), y: c.y + ry * sin(a))
}

/// Static paths for one instrument size and one birth place: the globe and the tilted equator.
struct RevealPaths {
    let center: CGPoint
    let radius: CGFloat
    let outline: Path
    let graticule: [Path]
    let meridian: Path
    let equator: Path

    init(center: CGPoint, radius: CGFloat, facts: ChartRevealFacts) {
        self.center = center
        self.radius = radius
        outline = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        let lat0 = (facts.latitude ?? 0) * .pi / 180
        let lon0 = (facts.longitude ?? 0) * .pi / 180
        func project(_ lat: Double, _ lon: Double) -> CGPoint? {
            let dl = lon - lon0
            if sin(lat0) * sin(lat) + cos(lat0) * cos(lat) * cos(dl) < 0 { return nil }
            return CGPoint(x: center.x + radius * cos(lat) * sin(dl),
                           y: center.y - radius * (cos(lat0) * sin(lat) - sin(lat0) * cos(lat) * cos(dl)))
        }
        func trace(_ points: [(Double, Double)]) -> Path? {
            var path = Path()
            var drawing = false, any = false
            for (lat, lon) in points {
                if let p = project(lat, lon) {
                    if drawing { path.addLine(to: p) } else { path.move(to: p) }
                    drawing = true; any = true
                } else {
                    drawing = false
                }
            }
            return any ? path : nil
        }
        let rad = Double.pi / 180
        let parallels = stride(from: -75, through: 75, by: 15).compactMap { lat in
            trace((0 ... 120).map { (Double(lat) * rad, (-180 + Double($0) * 3) * rad) })
        }
        let meridians = stride(from: 0, to: 360, by: 15).compactMap { lon in
            trace((0 ... 60).map { ((-90 + Double($0) * 3) * rad, Double(lon) * rad) })
        }
        graticule = parallels + meridians
        var m = Path()
        m.move(to: CGPoint(x: center.x, y: center.y - radius))
        m.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        meridian = m
        let eps = (facts.obliquity ?? 23.4393) * rad
        var eq = Path()
        for i in 0 ... 120 {
            let t = 2 * Double.pi * Double(i) / 120
            let x = radius * cos(t), y = radius * eclipticSquash * sin(t)
            let p = CGPoint(x: center.x + x * cos(eps) - y * sin(eps), y: center.y + x * sin(eps) + y * cos(eps))
            if i == 0 { eq.move(to: p) } else { eq.addLine(to: p) }
        }
        equator = eq
    }
}

// MARK: - The painter

struct RevealPainter {
    let facts: ChartRevealFacts
    let paths: RevealPaths
    /// The rule under the birth details.
    let rule: CGRect

    private var center: CGPoint { paths.center }
    private var radius: CGFloat { paths.radius }
    private typealias M = RevealMotion

    static let small = OrbitaraFont.custom(.sans, size: 10).monospacedDigit()
    static let tiny = OrbitaraFont.custom(.sans, size: 9)

    // Shapes of the hairline.
    private func ruleShape(_ left: CGFloat, _ right: CGFloat, _ y: CGFloat) -> [CGPoint] {
        (0 ..< hairlinePoints).map { i in CGPoint(x: left + (right - left) * CGFloat(i) / CGFloat(hairlinePoints - 1), y: y) }
    }

    private func parallelShape() -> [CGPoint] {
        let phi = (facts.latitude ?? 0) * .pi / 180
        return (0 ..< hairlinePoints).map { i in
            let dl = (-90 + 180 * Double(i) / Double(hairlinePoints - 1)) * .pi / 180
            return CGPoint(x: center.x + radius * cos(phi) * sin(dl), y: center.y - radius * cos(phi) * sin(phi) * (1 - cos(dl)))
        }
    }

    private func ringShape(_ rx: CGFloat, _ ry: CGFloat, _ rotation: Double) -> [CGPoint] {
        (0 ..< hairlinePoints).map { i in revealRingPoint(center, rx, ry, 360 * Double(i) / Double(hairlinePoints - 1), rotation) }
    }

    private var dayLine: (CGFloat, CGFloat) { (center.x - radius * 1.08, center.x + radius * 1.08) }
    private func lineShape() -> [CGPoint] { ruleShape(dayLine.0, dayLine.1, center.y) }

    private func dayX(_ d: Double) -> CGFloat {
        let birth = facts.daysFromJ2000 ?? 0
        let pad = max(abs(birth) * 0.14, 180)
        let lo = min(birth, 0) - pad, hi = max(birth, 0) + pad
        return dayLine.0 + (dayLine.1 - dayLine.0) * CGFloat((d - lo) / (hi - lo))
    }

    private func morph(_ ctx: GraphicsContext, _ a: [CGPoint], _ b: [CGPoint], _ t: Double, _ color: Color, _ width: CGFloat, from: Double = 0, to: Double = 1) {
        let first = min(max(Int(from * Double(hairlinePoints - 1)), 0), hairlinePoints - 1)
        let last = min(max(Int(to * Double(hairlinePoints - 1)), first), hairlinePoints - 1)
        guard last > first else { return }
        var path = Path()
        for i in first ... last {
            let p = CGPoint(x: a[i].x + (b[i].x - a[i].x) * t, y: a[i].y + (b[i].y - a[i].y) * t)
            if i == first { path.move(to: p) } else { path.addLine(to: p) }
        }
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func partial(_ ctx: GraphicsContext, _ path: Path, _ fraction: Double, _ color: Color, _ width: CGFloat) {
        guard fraction > 0 else { return }
        ctx.stroke(fraction >= 1 ? path : path.trimmedPath(from: 0, to: fraction), with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func line(_ ctx: GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: CGFloat) {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func circle(_ ctx: GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color, stroke: CGFloat? = nil) {
        let p = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        if let stroke { ctx.stroke(p, with: .color(color), lineWidth: stroke) } else { ctx.fill(p, with: .color(color)) }
    }

    /// An arc in screen degrees (0 at three o'clock, positive clockwise), as Compose draws one.
    private func arc(_ ctx: GraphicsContext, _ r: CGFloat, start: Double, sweep: Double, _ color: Color, _ width: CGFloat) {
        guard abs(sweep) > 0.01 else { return }
        var p = Path()
        let steps = max(Int(abs(sweep) / 3), 2)
        for i in 0 ... steps {
            let a = (start + sweep * Double(i) / Double(steps)) * .pi / 180
            let pt = CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    static func label(_ ctx: GraphicsContext, _ text: String, _ color: Color, _ at: CGPoint, _ alpha: Double, font: Font = small, tracking: CGFloat = 0, alignX: CGFloat = 0.5, alignY: CGFloat = 0.5) {
        guard alpha > 0.001, !text.isEmpty else { return }
        var c = ctx
        c.opacity = min(alpha, 1)
        c.draw(Text(text).font(font).tracking(tracking).foregroundColor(color), at: at, anchor: UnitPoint(x: alignX, y: alignY))
    }

    private func drawGlobe(_ ctx: GraphicsContext, _ progress: Double, _ alpha: Double) {
        guard alpha > 0, facts.hasCoordinates else { return }
        partial(ctx, paths.outline, M.ease(progress / 0.7), Color.ink.opacity(0.30 * alpha), 0.6)
        for (i, p) in paths.graticule.enumerated() {
            partial(ctx, p, M.ease((progress - Double(i) * 0.012) / 0.6), Color.ink.opacity(0.16 * alpha), 0.6)
        }
        partial(ctx, paths.meridian, M.ease((progress - 0.2) / 0.6), Color.gold.opacity(0.40 * alpha), 0.6)
    }

    private func drawPin(_ ctx: GraphicsContext, _ position: CGPoint, _ t: Double, alpha: Double = 1) {
        guard t > 0, alpha > 0 else { return }
        let p = CGPoint(x: position.x, y: position.y + (1 - M.easeOut(t)) * -18)
        let s = M.settle(t)
        circle(ctx, p, 6 * s, .canvas)
        circle(ctx, p, 5.5 * s, Color.gold.opacity(alpha * M.ease(t)), stroke: 0.9)
        circle(ctx, p, 2.2 * s, Color.ink.opacity(alpha * M.ease(t)))
    }

    func drawCoordinates(_ ctx: GraphicsContext, _ ms: Double, globe: Double) {
        let grow = M.ease(M.window(ms, 1300, 800))
        let descend = M.ease((globe - 0.30) / 0.45)
        let b = parallelShape()
        morph(ctx, ruleShape(rule.minX, rule.maxX, rule.midY), b, descend, .gold, 1.1, from: 0.5 - 0.5 * grow, to: 0.5 + 0.5 * grow)
        drawGlobe(ctx, globe, 1)
        drawPin(ctx, center, (globe - 0.70) / 0.30)
        let a = M.ease((globe - 0.75) / 0.25)
        if let lat = facts.latitude {
            Self.label(ctx, "\(ChartMath.fixed(abs(lat), 2))°\(lat < 0 ? "S" : "N")", .inkSecondary,
                       CGPoint(x: center.x + radius * 0.98, y: b[hairlinePoints - 1].y - 9), a, alignX: 1)
        }
        if let lon = facts.longitude {
            Self.label(ctx, "\(ChartMath.fixed(abs(lon), 2))°\(lon < 0 ? "W" : "E")", .inkSecondary,
                       CGPoint(x: center.x + 6, y: center.y - radius - 8), a, alignX: 0)
        }
    }

    func drawDays(_ ctx: GraphicsContext, _ ms: Double) {
        drawGlobe(ctx, 1, 1 - M.ease(M.window(ms, 0, 600)))
        morph(ctx, parallelShape(), lineShape(), M.ease(M.window(ms, 0, 900)), .gold, 1.1)
        guard let birthD = facts.daysFromJ2000 else { return }
        let y = center.y
        let ticks = M.ease(M.window(ms, 700, 900))
        let years = Int(abs(birthD) / 365.25)
        let step = years > 60 ? 5 : 1
        let dir = birthD < 0 ? -1.0 : 1.0
        var k = step
        while k <= years {
            let f = Double(k) / Double(max(years, 1))
            let a = min(max((ticks - (1 - f) * 0.6) / 0.4, 0), 1)
            if a > 0 {
                let x = dayX(dir * Double(k) * 365.25)
                line(ctx, CGPoint(x: x, y: y - 3), CGPoint(x: x, y: y + 3), Color.ink.opacity(0.28 * a), 0.7)
            }
            k += step
        }
        let labelsIn = M.ease(M.window(ms, 900, 500))
        let j = CGPoint(x: dayX(0), y: y)
        line(ctx, CGPoint(x: j.x, y: y - 8), CGPoint(x: j.x, y: y + 8), Color.ink.opacity(0.7 * labelsIn), 0.7)
        Self.label(ctx, "J2000.0", .inkSecondary, CGPoint(x: j.x, y: y + 18), labelsIn)
        let b = CGPoint(x: dayX(birthD), y: y)
        let travel = M.ease(M.window(ms, 200, 900))
        drawPin(ctx, CGPoint(x: center.x + (b.x - center.x) * travel, y: center.y + (b.y - center.y) * travel), 1)
        Self.label(ctx, facts.knownTime ? "birth" : "birth (noon)", .inkSecondary, CGPoint(x: b.x, y: y + 18), labelsIn)
        let count = M.ease(M.window(ms, 3900, 600))
        if count > 0 {
            let top = y - 20
            let x0 = min(b.x, j.x)
            line(ctx, CGPoint(x: x0, y: top), CGPoint(x: x0 + abs(j.x - b.x) * count, y: top), Color.gold.opacity(0.6 * count), 0.7)
            Self.label(ctx, "D = \(ChartMath.fixed(birthD, 2)) days", .ink, CGPoint(x: (b.x + j.x) / 2, y: top - 11), count)
        }
    }

    private func drawDial(_ ctx: GraphicsContext, alpha: Double, rotation: Double, ry: CGFloat) {
        guard alpha > 0 else { return }
        for h in 0 ..< 24 {
            let inner: CGFloat = h % 6 == 0 ? 0.89 : 0.93
            line(ctx, revealRingPoint(center, radius * 0.97, ry * 0.97, Double(h) * 15, rotation),
                 revealRingPoint(center, radius * inner, ry * inner, Double(h) * 15, rotation), Color.ink.opacity(0.35 * alpha), 0.7)
        }
        for (i, text) in ["0°", "90°", "180°", "270°"].enumerated() {
            Self.label(ctx, text, .inkSecondary, revealRingPoint(center, radius * 1.13, ry * 1.13, Double(i) * 90, rotation), alpha)
        }
    }

    private func drawLstMarker(_ ctx: GraphicsContext, _ lst: Double, rotation: Double, ry: CGFloat, _ t: Double, alpha: Double = 1) {
        guard t > 0, alpha > 0 else { return }
        let a = M.ease(t) * alpha
        line(ctx, revealRingPoint(center, radius * 0.66, ry * 0.66, lst, rotation), revealRingPoint(center, radius * 1.05, ry * 1.05, lst, rotation), Color.gold.opacity(a), 1)
        circle(ctx, revealRingPoint(center, radius, ry, lst, rotation), 3 * M.settle(t), Color.gold.opacity(a))
        Self.label(ctx, "LST \(ChartMath.fixed(lst, 2))°", .ink, revealRingPoint(center, radius * 1.26, ry * 1.26, lst, rotation), a)
    }

    func drawTurn(_ ctx: GraphicsContext, _ ms: Double) {
        morph(ctx, lineShape(), ringShape(radius, radius, 0), M.ease(M.window(ms, 0, 900)), .gold, 1.1)
        if let d = facts.daysFromJ2000 {
            drawPin(ctx, CGPoint(x: dayX(d), y: center.y), 1, alpha: 1 - M.ease(M.window(ms, 0, 400)))
        }
        drawDial(ctx, alpha: M.ease(M.window(ms, 500, 700)), rotation: 0, ry: radius)
        if facts.knownTime, let gmst = facts.gmst, let lst = facts.lst, let lon = facts.longitude {
            arc(ctx, radius * 0.86, start: 180, sweep: -gmst * M.ease(M.window(ms, 900, 1700)), .gold, 2)
            Self.label(ctx, "GMST \(ChartMath.fixed(gmst, 2))°", .gold, revealRingPoint(center, radius * 0.60, radius * 0.60, gmst, 0), M.ease(M.window(ms, 2300, 500)))
            arc(ctx, radius * 0.74, start: 180 - gmst, sweep: -lon * M.ease(M.window(ms, 2600, 1000)), Color.ink.opacity(0.6), 1.4)
            drawLstMarker(ctx, lst, rotation: 0, ry: radius, M.window(ms, 3600, 600))
        }
        circle(ctx, center, 2, .ink)
    }

    /// The horizon, wiped in from the east, with the sky below it veiled.
    private func drawHorizonLine(_ ctx: GraphicsContext, _ wipe: Double) {
        guard wipe > 0 else { return }
        let left = center.x - radius * 1.18, right = center.x + radius * 1.18
        let edge = left + (right - left) * wipe
        let feather: CGFloat = 24
        ctx.fill(Path(CGRect(x: left, y: center.y + 0.5, width: max(0, edge - left), height: radius * 0.62)), with: .color(Color.canvas.opacity(0.55)))
        let span = right - left + feather
        let solid = min(max((edge - left) / span, 0), 1)
        let fade = min(max((edge - left + feather) / span, 0), 1)
        var p = Path()
        p.move(to: CGPoint(x: left, y: center.y))
        p.addLine(to: CGPoint(x: right, y: center.y))
        let ink = Color.ink.opacity(0.85)
        ctx.stroke(p, with: .linearGradient(Gradient(stops: [.init(color: ink, location: 0), .init(color: ink, location: solid), .init(color: ink.opacity(0), location: max(fade, solid))]),
                                            startPoint: CGPoint(x: left, y: center.y), endPoint: CGPoint(x: right + feather, y: center.y)), lineWidth: 0.8)
    }

    func drawHorizon(_ ctx: GraphicsContext, _ ms: Double) {
        let known = facts.knownTime && facts.ascendantTropical != nil
        let turn = M.ease(M.window(ms, 0, 1200))
        let shortest = ChartMath.norm360(facts.ringRotation + 180) - 180
        let rotation = known ? shortest * turn : 0
        let ry = radius + (radius * eclipticSquash - radius) * turn
        let ring = ringShape(radius, ry, rotation)
        morph(ctx, ring, ring, 0, .gold, 1.1)
        drawDial(ctx, alpha: 1 - M.ease(M.window(ms, 0, 500)), rotation: rotation, ry: ry)
        if facts.knownTime, let lst = facts.lst {
            drawLstMarker(ctx, lst, rotation: rotation, ry: ry, 1, alpha: 1 - M.ease(M.window(ms, 600, 600)))
        }
        partial(ctx, paths.equator, M.ease(M.window(ms, 800, 800)), Color.ink.opacity(0.38), 0.7)
        if let eps = facts.obliquity {
            Self.label(ctx, "ε \(ChartMath.fixed(eps, 2))°", .inkSecondary, CGPoint(x: center.x - radius * 0.62, y: center.y - radius * 0.40), M.ease(M.window(ms, 1400, 600)))
        }
        if known, let asc = facts.ascendantTropical {
            drawHorizonLine(ctx, M.ease(M.window(ms, 1600, 1200)))
            let a = M.ease(M.window(ms, 2800, 500))
            let p = revealRingPoint(center, radius, ry, facts.ringRotation, rotation)
            if a > 0 {
                line(ctx, CGPoint(x: p.x, y: p.y - 7), CGPoint(x: p.x, y: p.y + 7), Color.gold.opacity(a), 1.2)
                Self.label(ctx, "ASC \(ChartMath.fixed(asc, 2))°", .ink, CGPoint(x: p.x + 6, y: p.y - 16), a, alignX: 0)
            }
        }
        for (i, placement) in [facts.sun, facts.moon].enumerated() {
            guard let placement else { continue }
            let d = M.window(ms, 3000 + Double(i) * 250, 650)
            guard d > 0 else { continue }
            let longitude = facts.exactMoment ? placement.longitude : Double(placement.signIndex) * 30 + 15
            var p = revealRingPoint(center, radius, ry, longitude, rotation)
            p.y += (1 - M.easeOut(d)) * -40
            let r = 3.2 * M.settle(d)
            circle(ctx, p, r + 1.5, .canvas)
            if i == 0 { circle(ctx, p, r, Color.gold.opacity(M.ease(d))) } else { circle(ctx, p, r, Color.ink.opacity(M.ease(d)), stroke: 1.1) }
            let name = i == 0 ? "Sun" : "Moon"
            let label = facts.exactMoment ? "\(name) \(ChartMath.fixed(placement.longitude, 1))°" : "\(name) in \(placement.sign)"
            Self.label(ctx, label, .ink,
                       CGPoint(x: p.x, y: p.y + (i == 0 ? -14 : 14)), M.ease(M.window(ms, 3400 + Double(i) * 250, 400)))
        }
    }

    func drawResolve(_ ctx: GraphicsContext, _ ms: Double) {
        let open = M.ease(M.window(ms, 0, 900))
        let ry = radius * eclipticSquash + (radius - radius * eclipticSquash) * open
        let ring = ringShape(radius, ry, facts.ringRotation)
        morph(ctx, ring, ring, 0, .gold, 1.1)
        let fade = 1 - M.ease(M.window(ms, 0, 600))
        partial(ctx, paths.equator, 1, Color.ink.opacity(0.38 * fade), 0.7)
        if facts.rising != nil, facts.knownTime, fade > 0 {
            ctx.fill(Path(CGRect(x: center.x - radius * 1.18, y: center.y + 0.5, width: radius * 2.36, height: radius * 0.62)), with: .color(Color.canvas.opacity(0.55 * fade)))
        }
        Self.drawResolvedRing(ctx, center: center, radius: radius, ry: ry, facts: facts,
                              circleAlpha: 0.30 * open,
                              tick: { M.window(ms, 700 + Double($0) * 180, 260) },
                              lift: { M.window(ms, 2600 + Double($0) * 300, 700) },
                              axisAlpha: M.lerp(0.85, 0.35, open), axisExtent: M.lerp(1.18, 1.06, open), labels: true)
    }

    /// The resolved zodiac ring: an ink circle, twelve 30° ticks, the horizon axis and the three
    /// placements lifted just outside it. Shared by the film's last frame and the Big Three emblem.
    static func drawResolvedRing(_ ctx: GraphicsContext, center: CGPoint, radius: CGFloat, ry: CGFloat? = nil, facts: ChartRevealFacts,
                                 circleAlpha: Double = 0.30, tick: (Int) -> Double = { _ in 1 }, lift: (Int) -> Double = { _ in 1 },
                                 axisAlpha: Double = 0.35, axisExtent: Double = 1.06, labels: Bool = false, markerRadius: CGFloat = 3.2) {
        let ry = ry ?? radius
        let rotation = facts.ringRotation
        ctx.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - ry, width: radius * 2, height: ry * 2)), with: .color(Color.ink.opacity(circleAlpha)), lineWidth: 0.7)
        if facts.rising != nil, axisAlpha > 0 {
            var p = Path()
            p.move(to: CGPoint(x: center.x - radius * axisExtent, y: center.y))
            p.addLine(to: CGPoint(x: center.x + radius * axisExtent, y: center.y))
            ctx.stroke(p, with: .color(Color.ink.opacity(axisAlpha)), lineWidth: 0.8)
        }
        for k in 0 ..< 12 {
            let t = tick(k)
            guard t > 0 else { continue }
            let boundary = Double(k) * 30
            let s = 1 - 0.12 * t * M.settle(t)
            var p = Path()
            p.move(to: revealRingPoint(center, radius, ry, boundary, rotation))
            p.addLine(to: revealRingPoint(center, radius * s, ry * s, boundary, rotation))
            ctx.stroke(p, with: .color(Color.ink.opacity(0.55 * min(1, t * 2))), lineWidth: 0.7)
            if labels {
                label(ctx, String(ChartMath.signs[k].prefix(3)).uppercased(), .inkSecondary, revealRingPoint(center, radius * 0.8, ry * 0.8, boundary + 15, rotation), M.ease(t), font: tiny, tracking: 1)
            }
        }
        for (i, point) in RevealPoint.allCases.enumerated() {
            guard let placement = facts.placement(point), point != .rising || facts.knownTime else { continue }
            let l = lift(i)
            let longitude = facts.exactMoment ? placement.longitude : Double(placement.signIndex) * 30 + 15
            let on = revealRingPoint(center, radius, ry, longitude, rotation)
            let dx = on.x - center.x, dy = on.y - center.y
            let len = max(sqrt(dx * dx + dy * dy), 1)
            let dir = CGPoint(x: dx / len, y: dy / len)
            let pos = CGPoint(x: on.x + dir.x * radius * 0.14 * M.ease(l), y: on.y + dir.y * radius * 0.14 * M.ease(l))
            if l > 0 {
                var p = Path()
                p.move(to: on)
                p.addLine(to: pos)
                ctx.stroke(p, with: .color(Color.gold.opacity(0.5 * M.ease(l))), lineWidth: 0.7)
            }
            let r = markerRadius * M.settle(l)
            ctx.fill(Path(ellipseIn: CGRect(x: pos.x - r - 1.5, y: pos.y - r - 1.5, width: (r + 1.5) * 2, height: (r + 1.5) * 2)), with: .color(.canvas))
            let marker = Path(ellipseIn: CGRect(x: pos.x - r, y: pos.y - r, width: r * 2, height: r * 2))
            if point == .moon { ctx.stroke(marker, with: .color(.ink), lineWidth: 1.1) } else { ctx.fill(marker, with: .color(.gold)) }
            if labels {
                label(ctx, point == .rising ? "ASC" : point.label.uppercased(), .ink, CGPoint(x: pos.x + dir.x * 12, y: pos.y + dir.y * 12), M.ease(l), font: tiny, tracking: 1)
            }
        }
    }
}

// MARK: - The inputs line

/// "14 Jan 1999 · 6:40 AM · 19.08°N 72.88°E". In the film the three values start stacked over the
/// instrument and collapse into this line; the Big Three draws the same line at rest.
enum RevealInputs {
    static let font = OrbitaraFont.sans(13).monospacedDigit()

    static func draw(_ ctx: GraphicsContext, facts: ChartRevealFacts, band: CGRect, stackCenter: CGPoint? = nil,
                     collapse: Double = 1, swap: Double = 1, alpha: Double = 1) {
        guard alpha > 0 else { return }
        let coords = facts.coordinatesLabel
        func resolve(_ s: String, _ color: Color) -> GraphicsContext.ResolvedText { ctx.resolve(Text(s).font(font).tracking(0.15).foregroundColor(color)) }
        let texts = [resolve(facts.dateLabel, .ink), resolve(facts.timeLabel ?? "time unknown", .inkSecondary),
                     resolve(facts.placeShort, .inkSecondary), resolve(coords ?? facts.placeShort, .inkSecondary),
                     resolve("·", .inkSecondary), resolve("·", .inkSecondary)]
        let sizes = texts.map { $0.measure(in: CGSize(width: 1000, height: 100)) }
        let k = min(max(collapse, 0), 1)
        let q = coords != nil ? min(max(swap, 0), 1) : 0
        let gap: CGFloat = 8
        let slot = sizes[2].width + (sizes[3].width - sizes[2].width) * q
        let total = sizes[0].width + sizes[1].width + slot + sizes[4].width + sizes[5].width + gap * 4
        let fit = min(1, band.width / total)
        var x = band.midX - total * fit / 2
        func advance(_ w: CGFloat) -> CGFloat { let c = x + w * fit / 2; x += (w + gap) * fit; return c }
        let dateX = advance(sizes[0].width), sep1X = advance(sizes[4].width), timeX = advance(sizes[1].width)
        let sep2X = advance(sizes[5].width), placeX = advance(slot)
        let inline = [dateX, timeX, placeX, sep1X, sep2X]
        let sc = stackCenter ?? CGPoint(x: band.midX, y: band.midY)
        let stackScale: CGFloat = 1.9
        let spacing = sizes[0].height * stackScale * 1.15
        func place(_ i: Int, _ slotIndex: Int, _ row: Int, _ opacity: Double) {
            guard opacity > 0.001 else { return }
            let stacked = CGPoint(x: sc.x, y: sc.y + CGFloat(row - 1) * spacing)
            let to = CGPoint(x: inline[slotIndex], y: band.midY)
            let c = CGPoint(x: stacked.x + (to.x - stacked.x) * k, y: stacked.y + (to.y - stacked.y) * k)
            let s = stackScale + (fit - stackScale) * k
            var g = ctx
            g.opacity = alpha * opacity
            g.translateBy(x: c.x, y: c.y)
            g.scaleBy(x: s, y: s)
            g.draw(texts[i], at: .zero, anchor: .center)
        }
        place(0, 0, 0, 1)
        place(1, 1, 1, 1)
        place(2, 2, 2, 1 - q)
        place(3, 2, 2, q)
        let sep = min(max((k - 0.6) / 0.4, 0), 1)
        for (i, cx) in [(4, inline[3]), (5, inline[4])] {
            var g = ctx
            g.opacity = alpha * sep
            g.translateBy(x: cx, y: band.midY)
            g.scaleBy(x: fit, y: fit)
            g.draw(texts[i], at: .zero, anchor: .center)
        }
    }
}

// MARK: - Ledgers and copy

struct RevealLedgerView: View {
    let lines: [LedgerLine]
    let ms: Double
    var complete = false

    var body: some View {
        // Typing and digit rolls advance in 40 ms steps, as on Android.
        let now = complete ? Double.greatestFiniteMagnitude : floor(ms / 40) * 40
        VStack(spacing: 0) {
            ForEach(lines) { line in
                let t = now - line.at
                if line.ruleAbove {
                    Rectangle().fill(Color.separatorOpaque).frame(height: 0.7).opacity(t >= 0 ? 1 : 0).padding(.vertical, 3)
                }
                let chars = complete ? line.label.count : min(max(Int(t / line.typeMs * Double(line.label.count)), 0), line.label.count)
                let vt = complete ? 1 : min(max((t - line.typeMs) / line.rollMs, 0), 1)
                let value: String = !complete && t < line.typeMs ? "" : (line.rollFrom != nil && vt < 1 ? RevealLedgers.rollDigits(from: line.rollFrom!, to: line.value, t: vt) : line.value)
                let active = !complete && t >= 0 && t < line.typeMs + line.rollMs + 450
                HStack(spacing: 8) {
                    Text(String(line.label.prefix(chars)))
                        .foregroundStyle(active ? Color.gold : Color.inkSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(value)
                        .foregroundStyle(line.emphasis ? Color.ink : Color.ink.opacity(0.86))
                        .lineLimit(1)
                }
                .font(RevealInputs.font)
                .frame(height: 22)
            }
        }
    }
}

/// Each number dissolving into its sign: "293.42° → ⌊293.42 ÷ 30⌋ = 9" becomes "Capricorn 23° 25′".
struct RevealResolveLedger: View {
    let facts: ChartRevealFacts
    let ms: Double
    var complete = false

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(RevealPoint.allCases.enumerated()), id: \.offset) { i, point in
                let start = 2600 + Double(i) * 300
                let swap = complete ? 1 : RevealMotion.ease(RevealMotion.window(ms, start + 900, 500))
                HStack(spacing: 0) {
                    Text(point.label)
                        .font(OrbitaraFont.sans(11)).tracking(1.2)
                        .foregroundStyle(Color.gold)
                        .frame(width: 64, alignment: .leading)
                    if let p = facts.placement(point) {
                        let lon = ChartMath.fixed(p.longitude, 2)
                        ZStack(alignment: .trailing) {
                            Text("\(lon)° → ⌊\(lon) ÷ 30⌋ = \(p.signIndex)")
                                .font(RevealInputs.font).foregroundStyle(Color.inkSecondary)
                                .opacity(complete || !facts.exactMoment ? 0 : 1 - swap)
                            .accessibilityHidden(true)
                            Text(facts.exactMoment ? "\(p.sign)   \(p.degreeLabel)" : p.sign)
                                .font(OrbitaraFont.sans(15).monospacedDigit()).foregroundStyle(Color.ink)
                                .opacity(swap)
                                .offset(y: (1 - swap) * 4)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    } else {
                        Text(point == .rising && !facts.knownTime ? "needs a birth time" : "not confirmed")
                            .font(RevealInputs.font).foregroundStyle(Color.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .opacity(complete ? 1 : RevealMotion.ease(RevealMotion.window(ms, start, 350)))
            }
        }
    }
}

private func revealCopy(_ stage: RevealStage, _ f: ChartRevealFacts) -> [(String, Double)] {
    switch stage {
    // The brand line opens the film once, quietly, then the film proves it with real numbers.
    case .coordinates: [("Where astrology meets mathematics.", 300), ("A moment has coordinates.", 1900)]
    case .days: [("First, your birth as a count of days.", 300)]
    case .turn: f.knownTime ? [("Then, how far the sky had turned.", 300)]
        : [("Then, how far the sky had turned.", 300), ("Without a birth time, this angle stays open.", 1900)]
    case .horizon: f.knownTime && f.ascendantTropical != nil
        ? [("Where your horizon met the Sun’s path.", 300), ("Counted from the March equinox, as Western astrology does.", 4100)]
        : [("The Sun’s path across the sky.", 300), ("Rising needs a confirmed birth time and place.", 3000)]
    case .resolve: [("The signs your birth details can establish.", 300),
                    (f.exactMoment ? "The first impression is only part of your story." : "An exact birth time can complete this reading.", 4300)]
    }
}

/// The ORBITARA wordmark bar the film and the Big Three share.
struct RevealTopBar<Trailing: View>: View {
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Text("ORBITARA")
                .font(OrbitaraFont.custom(.wordmark, size: 13)).tracking(3.5)
                .foregroundStyle(Color.gold)
            Spacer()
            trailing
        }
        .padding(.leading, 24)
        .padding(.trailing, 12)
        .frame(height: 56)
    }
}

// MARK: - The film

struct ChartRevealFilm: View {
    let facts: ChartRevealFacts
    /// Called once, when the film ends or is skipped.
    let onReveal: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var finished = false
    @State private var skipReady = false

    private static let topBar: CGFloat = 56, band: CGFloat = 40, ruleHeight: CGFloat = 12
    private static let workings: CGFloat = 22 * 8 + 8, copy: CGFloat = 31 * 3 + 12

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let chrome = Self.topBar + Self.band + Self.ruleHeight + Self.workings + Self.copy + 16
            let side = min(max(h - chrome, 150), min(max(w - 40, 150), 380))
            let bandRect = CGRect(x: 24, y: Self.topBar, width: w - 48, height: Self.band)
            let ruleRect = CGRect(x: 24, y: Self.topBar + Self.band, width: w - 48, height: Self.ruleHeight)
            let instrument = CGRect(x: (w - side) / 2, y: ruleRect.maxY, width: side, height: side)
            let painter = RevealPainter(facts: facts,
                                        paths: RevealPaths(center: CGPoint(x: instrument.midX, y: instrument.midY), radius: side / 2 * revealRingFactor, facts: facts),
                                        rule: ruleRect)
            TimelineView(.animation(paused: finished || reduceMotion)) { timeline in
                let elapsed = reduceMotion ? Double.greatestFiniteMagnitude : timeline.date.timeIntervalSince(start) * 1000
                let (stage, ms) = RevealStage.at(elapsed, knownTime: facts.knownTime)
                let coordinatesMs = stage == .coordinates ? ms : RevealStage.coordinates.durationMs(knownTime: facts.knownTime)
                let globe = RevealMotion.window(coordinatesMs, RevealMotion.globeStartMs, RevealMotion.globeMs)
                ZStack(alignment: .top) {
                    Canvas { ctx, _ in
                        switch stage {
                        case .coordinates: painter.drawCoordinates(ctx, ms, globe: globe)
                        case .days: painter.drawDays(ctx, ms)
                        case .turn: painter.drawTurn(ctx, ms)
                        case .horizon: painter.drawHorizon(ctx, ms)
                        case .resolve: painter.drawResolve(ctx, ms)
                        }
                        RevealInputs.draw(ctx, facts: facts, band: bandRect,
                                          stackCenter: CGPoint(x: instrument.midX, y: instrument.midY),
                                          collapse: stage == .coordinates ? RevealMotion.ease(RevealMotion.window(ms, 1100, 900)) : 1,
                                          swap: facts.hasCoordinates ? RevealMotion.ease((globe - 0.45) / 0.30) : 0,
                                          alpha: stage == .coordinates ? RevealMotion.ease(RevealMotion.window(ms, 0, 400)) : 1)
                    }
                    .accessibilityHidden(true)

                    VStack(spacing: 0) {
                        RevealTopBar {
                            if reduceMotion {
                                EmptyView()
                            } else {
                                Button("Skip") { finish() }
                                    .font(OrbitaraFont.sans(14))
                                    .foregroundStyle(Color.inkSecondary)
                                    .frame(minWidth: 48, minHeight: 48)
                                    .opacity(skipReady && !finished ? 1 : 0)
                                    .allowsHitTesting(skipReady && !finished)
                                    .accessibilityHidden(!skipReady || finished)
                                    .animation(OrbitaraMotion.animation(.standard, reduced: reduceMotion), value: skipReady)
                            }
                        }
                        Color.clear.frame(height: Self.band + Self.ruleHeight + side + 8)
                        Group {
                            switch stage {
                            case .coordinates: RevealLedgerView(lines: RevealLedgers.coordinates(facts),
                                                                ms: globe > 0 ? RevealMotion.globeStartMs + globe * RevealMotion.globeMs : min(ms, RevealMotion.globeStartMs - 1))
                            case .days: RevealLedgerView(lines: RevealLedgers.days(facts), ms: ms)
                            case .turn: RevealLedgerView(lines: RevealLedgers.turn(facts), ms: ms)
                            case .horizon: RevealLedgerView(lines: RevealLedgers.horizon(facts), ms: ms)
                            case .resolve: RevealResolveLedger(facts: facts, ms: ms, complete: reduceMotion)
                            }
                        }
                        .id(stage)
                        .transition(.opacity)
                        .padding(.horizontal, 24)
                        .frame(height: Self.workings, alignment: .top)

                        VStack(spacing: 8) {
                            ForEach(Array(revealCopy(stage, facts).enumerated()), id: \.offset) { i, line in
                                let a = RevealMotion.ease(RevealMotion.window(ms, line.1, 700))
                                Text(line.0)
                                    .font(OrbitaraFont.serif(i == 0 ? 25 : 19))
                                    .foregroundStyle(i == 0 ? Color.ink : Color.inkSecondary)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .opacity(a)
                                    .offset(y: (1 - a) * 6)
                            }
                        }
                        .id(stage)
                        .transition(.opacity)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        Spacer(minLength: 0)
                        if reduceMotion {
                            ContinueButton(title: "See your Big Three") { finish() }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 18)
                        }
                    }
                    .animation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion), value: stage)
                }
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            do { try await Task.sleep(for: .seconds(RevealMotion.skipVisibleAfter)) } catch { return }
            skipReady = true
        }
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            // A light tick as each 30° sector of the ring settles.
            let resolveStart = RevealStage.totalMs(knownTime: facts.knownTime) - RevealStage.resolve.durationMs(knownTime: facts.knownTime)
            let haptic = UIImpactFeedbackGenerator(style: .light)
            for k in 0 ..< 12 {
                let at = (resolveStart + 700 + Double(k) * 180 + 200) / 1000
                let wait = at - Date().timeIntervalSince(start)
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard !Task.isCancelled, !finished else { return }
                haptic.impactOccurred()
            }
            let end = RevealStage.totalMs(knownTime: facts.knownTime) / 1000 + 0.6
            let wait = end - Date().timeIntervalSince(start)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onReveal()
    }
}
