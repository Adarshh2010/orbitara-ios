import ImageIO
import SwiftUI

/// A planet's surface map (Solar System Scope, CC BY 4.0, from NASA data) held as plain pixels, so
/// it can be wrapped round a sphere.
final class PlanetMap {
    let width: Int
    let height: Int
    let pixels: [UInt32]

    private static let cache: NSCache<NSString, PlanetMap> = {
        let cache = NSCache<NSString, PlanetMap>()
        cache.countLimit = 14
        return cache
    }()
    static let globes: Set<String> = ["sun", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]

    /// The tilt of the axis, in degrees, as each planet leans.
    static func tilt(_ id: String) -> Double {
        switch id {
        case "sun": 7
        case "mars": 25
        case "jupiter": 3
        case "saturn": 14
        case "uranus": 82
        case "neptune": 28
        default: 2
        }
    }

    static func load(_ name: String, small: Bool) -> PlanetMap? {
        let key = "\(name)@\(small)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        guard let url = Bundle.main.url(forResource: "planet_\(name)", withExtension: "webp"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              // A thumbnail needs a quarter of the map; a full page needs all of it.
              let map = PlanetMap(image, width: small ? max(image.width / 4, 1) : image.width,
                                  height: name == "saturn_ring" ? 1 : small ? max(image.height / 4, 1) : image.height)
        else { return nil }
        cache.setObject(map, forKey: key)
        return map
    }

    init?(_ image: CGImage, width: Int, height: Int) {
        var data = [UInt32](repeating: 0, count: width * height)
        let drawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.width = width
        self.height = height
        pixels = data
    }
}

/// The half of a sphere that faces the reader. Where each point falls on the map is worked out
/// once; turning the planet only slides the map underneath.
final class GlobeRenderer {
    private let side: Int
    private let map: PlanetMap
    private var place: [Int32] = []
    private var column: [Float] = []
    private var row: [Float] = []
    private var output: [UInt32]
    private var lastTurn = Double.nan
    private var lastImage: CGImage?

    init(map: PlanetMap, side: Int) {
        self.map = map
        self.side = side
        output = [UInt32](repeating: 0, count: side * side)
        let r = Float(side) / 2
        for y in 0 ..< side {
            let v = (Float(y) + 0.5 - r) / r
            for x in 0 ..< side {
                let u = (Float(x) + 0.5 - r) / r
                // A pixel past the edge is drawn too; the smooth circle over it makes the rim.
                guard u * u + v * v <= 1.03 else { continue }
                let clampedV = min(max(v, -0.9999), 0.9999)
                let latitude = asin(clampedV)
                let longitude = asin(min(max(u / max(cos(latitude), 0.0001), -1), 1))
                place.append(Int32(y * side + x))
                column.append((longitude / .pi + 0.5) * 0.5 * Float(map.width))
                row.append(min(max((latitude / .pi + 0.5) * Float(map.height) - 0.5, 0), Float(map.height) - 1.001))
            }
        }
    }

    /// The globe with the map turned by [turn] revolutions.
    func image(turn: Double) -> CGImage? {
        let whole = turn - turn.rounded(.down)
        if whole == lastTurn, let lastImage { return lastImage }
        let width = map.width, height = map.height
        let shift = Float(1 - whole) * Float(width)
        map.pixels.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { out in
                place.withUnsafeBufferPointer { place in
                    column.withUnsafeBufferPointer { column in
                        row.withUnsafeBufferPointer { row in
                            for n in 0 ..< place.count {
                                let cx = column[n] + shift
                                let x0 = Int(cx)
                                let fx = UInt32((cx - Float(x0)) * 256)
                                let y0 = Int(row[n])
                                let fy = UInt32((row[n] - Float(y0)) * 256)
                                let y1 = y0 + 1 < height ? y0 + 1 : y0
                                let xa = x0 % width, xb = (x0 + 1) % width
                                let a = Self.mix(source[y0 * width + xa], source[y0 * width + xb], fx)
                                let b = Self.mix(source[y1 * width + xa], source[y1 * width + xb], fx)
                                out[Int(place[n])] = Self.mix(a, b, fy)
                            }
                        }
                    }
                }
            }
        }
        let data = output.withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        lastTurn = whole
        lastImage = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        return lastImage
    }

    /// Two colours mixed, two channels at a time; [amount] is 0 to 256.
    @inline(__always) private static func mix(_ a: UInt32, _ b: UInt32, _ amount: UInt32) -> UInt32 {
        let keep = 256 - amount
        let low = (((a & 0x00FF_00FF) &* keep &+ (b & 0x00FF_00FF) &* amount) >> 8) & 0x00FF_00FF
        let high = (((a >> 8) & 0x00FF_00FF) &* keep &+ ((b >> 8) & 0x00FF_00FF) &* amount) & 0xFF00_FF00
        return low | high
    }
}

/// Saturn's rings seen at the same slant as on Android, drawn once.
enum SaturnRings {
    static let inner = 1.24, outer = 2.27, squash = 0.3
    private static let cache = NSCache<NSString, CGImage>()

    /// The whole ring as one picture, 2 × [outer] planet radii wide. Sand on paper, ice at night.
    static func image(radius r: CGFloat, dark: Bool, small: Bool) -> CGImage? {
        let key = "\(Int(r))\(dark)\(small)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        guard let map = PlanetMap.load("saturn_ring", small: false) else { return nil }
        let width = Int((r * CGFloat(outer) * 2).rounded(.up)), height = max(Int((r * CGFloat(outer * squash) * 2).rounded(.up)), 2)
        var out = [UInt32](repeating: 0, count: width * height)
        let tint: (UInt32, UInt32, UInt32) = dark ? (255, 255, 255) : (0xD9, 0xCB, 0xB0)
        for y in 0 ..< height {
            for x in 0 ..< width {
                let u = (Double(x) + 0.5 - Double(width) / 2) / Double(r)
                let v = (Double(y) + 0.5 - Double(height) / 2) / Double(r) / squash
                let distance = (u * u + v * v).squareRoot()
                guard distance >= inner, distance <= outer else { continue }
                let at = min(max(Int((distance - inner) / (outer - inner) * Double(map.width - 1)), 0), map.width - 1)
                let p = map.pixels[at]
                let red = (p & 0xFF) * tint.0 / 255, green = ((p >> 8) & 0xFF) * tint.1 / 255, blue = ((p >> 16) & 0xFF) * tint.2 / 255
                out[y * width + x] = red | (green << 8) | (blue << 16) | (p & 0xFF00_0000)
            }
        }
        let data = out.withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// A planet as a real globe that turns slowly, lit from the upper left; Saturn wears its rings.
/// Still under Reduce Motion (Android: PlanetGlobe.kt).
struct PlanetGlobe: View {
    let id: String
    let size: CGFloat
    /// Seconds for one turn; nil keeps it still.
    var turnSeconds: Double? = 70
    /// A large globe: it arrives with a sunrise, and a tap turns it once.
    var playful = false
    var nudge = 0.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var scale
    @State private var renderer: GlobeRenderer?
    @State private var visible = false
    @State private var arrived = false
    @State private var dawn = 0.0
    @State private var spin = -0.12
    @State private var turning = false
    @State private var taps = 0

    private var small: Bool { size <= 64 }
    private var moves: Bool { turnSeconds != nil && OrbitaraMotion.ambient(reduced: reduceMotion) }
    private var radius: CGFloat { size / 2 / (id == "saturn" ? 2.3 : 1.02) }

    var body: some View {
        TimelineView(.animation(minimumInterval: small ? 1 / 12 : 1 / 30, paused: !moves || !visible)) { timeline in
            let turn = moves ? OrbitaraMotion.cycle(timeline.date, seconds: turnSeconds ?? 70) : 0.2
            GlobeFace(id: id, radius: radius, small: small, renderer: renderer, turn: turn + nudge,
                      spin: playful && !reduceMotion ? spin : 0, dawn: playful && !reduceMotion ? dawn : 1)
        }
        .frame(width: size, height: size)
        .opacity(arrived ? 1 : 0)
        .onScreen($visible)
        .task(id: id) {
            guard let map = PlanetMap.load(id, small: small) else { return }
            renderer = GlobeRenderer(map: map, side: max(min(Int(radius * 2 * min(scale, small ? 3 : 2)), 460), 8))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { arrived = true }
        }
        .onChange(of: visible && renderer != nil, initial: true) { _, ready in
            guard ready, playful, !reduceMotion, dawn == 0 else { return }
            withAnimation(.timingCurve(0.22, 0.61, 0.2, 1, duration: 3.6)) { spin = 0 }
            withAnimation(.timingCurve(0.22, 0.61, 0.2, 1, duration: 3.2).delay(0.15)) { dawn = 1 }
        }
        .contentShape(Circle())
        .onTapGesture {
            guard playful, !reduceMotion, !turning else { return }
            turning = true
            taps += 1
            withAnimation(.timingCurve(0.45, 0.05, 0.15, 1, duration: 4.2)) { spin += 0.5 } completion: { turning = false }
        }
        .allowsHitTesting(playful)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityHidden(true)
    }
}

private struct GlobeFace: View, Animatable {
    let id: String
    let radius: CGFloat
    let small: Bool
    let renderer: GlobeRenderer?
    let turn: Double
    var spin: Double
    var dawn: Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var scale

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(spin, dawn) }
        set { spin = newValue.first; dawn = newValue.second }
    }

    var body: some View {
        let ball = renderer?.image(turn: turn + spin)
        let ring = id == "saturn" ? SaturnRings.image(radius: radius * min(scale, 2), dark: colorScheme == .dark, small: small) : nil
        Canvas { context, size in
            guard let ball else { return }
            let c = CGPoint(x: size.width / 2, y: size.height / 2), r = radius
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            let ringRect = CGRect(x: c.x - r * SaturnRings.outer, y: c.y - r * SaturnRings.outer * SaturnRings.squash,
                                  width: r * SaturnRings.outer * 2, height: r * SaturnRings.outer * SaturnRings.squash * 2)
            func half(front: Bool) {
                guard let ring else { return }
                context.drawLayer { layer in
                    layer.translateBy(x: c.x, y: c.y)
                    layer.rotate(by: .degrees(PlanetMap.tilt(id)))
                    layer.translateBy(x: -c.x, y: -c.y)
                    layer.clip(to: Path(CGRect(x: ringRect.minX, y: front ? c.y : ringRect.minY, width: ringRect.width, height: ringRect.height / 2)))
                    layer.draw(Image(decorative: ring, scale: 1), in: ringRect)
                }
            }
            half(front: false)
            context.drawLayer { layer in
                layer.clip(to: disc)
                layer.translateBy(x: c.x, y: c.y)
                layer.rotate(by: .degrees(PlanetMap.tilt(id)))
                layer.translateBy(x: -c.x, y: -c.y)
                layer.draw(Image(decorative: ball, scale: 1).interpolation(.high), in: CGRect(x: c.x - r - 0.5, y: c.y - r - 0.5, width: r * 2 + 1, height: r * 2 + 1))
            }
            // The Sun only darkens at its edge; everything else is lit from the upper left.
            if id == "sun" {
                context.fill(disc, with: .radialGradient(Gradient(stops: [
                    .init(color: .clear, location: 0.55), .init(color: Color(red: 0.23, green: 0.08, blue: 0).opacity(0.5), location: 1),
                ]), center: c, startRadius: 0, endRadius: r))
            } else {
                func lerp(_ a: Double, _ b: Double) -> Double { a + (b - a) * dawn }
                context.fill(disc, with: .radialGradient(Gradient(stops: [
                    .init(color: .clear, location: 0), .init(color: .black.opacity(0.04), location: 0.3),
                    .init(color: .black.opacity(0.2), location: 0.55), .init(color: .black.opacity(0.55), location: 0.78),
                    .init(color: .black.opacity(0.86), location: 1),
                ]), center: CGPoint(x: c.x - r * lerp(1.25, 0.42), y: c.y - r * lerp(0.75, 0.38)), startRadius: 0, endRadius: r * lerp(1.05, 1.62)))
            }
            half(front: true)
        }
    }
}
