import ImageIO
import SwiftUI

/// One whole lunation in 72 frames, a frame every five degrees past new: NASA's Scientific
/// Visualization Studio (public domain), turned to lunar north and cropped to the disc.
enum MoonFrames {
    static let count = 72
    static let degrees = 360.0 / Double(count)
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    static func index(_ angle: Double) -> Int {
        let n = Int((angle / degrees).rounded(.down)) % count
        return n < 0 ? n + count : n
    }

    static func image(_ frame: Int, pixels: Int) -> CGImage? {
        let size = pixels <= 160 ? 160 : pixels <= 330 ? 330 : 600
        let key = "\(frame)@\(size)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        guard let image = read(frame, size: size) else { return nil }
        cache.setObject(image, forKey: key, cost: image.width * image.height * 4)
        return image
    }

    nonisolated static func read(_ frame: Int, size: Int) -> CGImage? {
        guard let url = Bundle.main.url(forResource: String(format: "moon_%02d", frame), withExtension: "webp"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }
}

/// The Moon at [elongation] degrees past new, blended between its two nearest frames, so moving
/// the angle moves the light across the disc without a step. Animating the angle animates the light.
struct MoonFilm: View, Animatable {
    var elongation: Double
    let size: CGFloat
    @Environment(\.displayScale) private var scale

    init(elongation: Double, size: CGFloat) {
        self.elongation = elongation
        self.size = size
    }

    var animatableData: Double {
        get { elongation }
        set { elongation = newValue }
    }

    var body: some View {
        let pixels = Int(size * scale)
        let at = MoonFrames.index(elongation)
        let step = elongation / MoonFrames.degrees
        let blend = step - step.rounded(.down)
        Canvas { context, canvas in
            // A hair inside the edge, so no black from outside the disc shows on paper.
            let r = min(canvas.width, canvas.height) / 2 - 0.5
            let rect = CGRect(origin: .zero, size: canvas)
            context.clip(to: Path(ellipseIn: CGRect(x: canvas.width / 2 - r, y: canvas.height / 2 - r, width: r * 2, height: r * 2)))
            if let base = MoonFrames.image(at, pixels: pixels) {
                context.draw(Image(decorative: base, scale: 1).interpolation(.high), in: rect)
            }
            if blend > 0.01, let next = MoonFrames.image((at + 1) % MoonFrames.count, pixels: pixels) {
                context.opacity = blend
                context.draw(Image(decorative: next, scale: 1).interpolation(.high), in: rect)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A Moon whose light crosses the disc once, when it is scrolled to, and rests on its phase.
struct ArrivingMoon: View {
    let angle: Double
    let size: CGFloat
    var seconds = 2.2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var shown = 0.0

    var body: some View {
        MoonFilm(elongation: reduceMotion ? angle : shown, size: size)
            .onScreen($visible)
            .onChange(of: visible, initial: true) { settle() }
            .onChange(of: angle) { settle() }
    }

    private func settle() {
        guard visible, shown != angle else { return }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: seconds)) { shown = angle }
    }
}

/// A small real Moon filling and emptying, one cycle every eight seconds (Android: TypingMoon).
struct TurningMoon: View {
    var size: CGFloat = 36
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused || reduceMotion)) { timeline in
            MoonFilm(elongation: reduceMotion ? TonightMoon.angle : TonightMoon.angle + OrbitaraMotion.cycle(timeline.date, seconds: 8) * 360, size: size)
        }
    }
}
