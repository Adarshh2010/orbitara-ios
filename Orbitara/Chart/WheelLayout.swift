import CoreGraphics
import Foundation

/// One body on the wheel: name, ecliptic longitude, retrograde, and its house when known.
nonisolated struct WheelBody: Equatable, Sendable {
    var name: String
    var longitude: Double
    var isRetrograde = false
    var house = 0
}

nonisolated enum ZodiacNames {
    static let western = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]
}

nonisolated func norm360(_ d: Double) -> Double { ((d.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) }

/// Aspects as the Android app's AspectEngine finds them, conjunctions aside (the wheel does not
/// draw them). To move into the shared Kotlin core with the rest of the chart logic.
nonisolated enum WheelAspect: CaseIterable, Sendable {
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

nonisolated struct WheelLayout: Equatable, Sendable {
    struct Placed: Equatable, Sendable {
        let body: WheelBody
        let longitude: Double
        let displayLongitude: Double
        let glyph: CGPoint
        let hitRadius: CGFloat
    }

    struct Aspect: Equatable, Sendable {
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

