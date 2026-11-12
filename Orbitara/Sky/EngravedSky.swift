import SwiftUI

/// Orbitara's background: a real piece of sky, engraved (Android: ui/components/sky/EngravedSky.kt).
///
/// Three things, drawn as one print: the actual stars to magnitude 5.2 and the constellation lines
/// around a constellation; that constellation's figure from Hevelius's atlas, placed on its own
/// stars; and the constellation's own lines, a little stronger than the rest.
///
/// Motion, each with a reason: once per plate per session the constellation draws itself (lines
/// traced, stars on brightest first, then the engraving settles in); always, unless Reduce Motion
/// is on, the sky swings through a shallow arc around a point far above the screen (about two
/// degrees over a minute) and breathes on a seven-second swell. Nothing twinkles, nothing is random.
struct EngravedSky: View {
    var plate: SkyPlate?
    var placement: SkyPlacement = .headerEnd
    var intensity: CGFloat = 1
    var grain = true
    /// Share/export art uses the full settled drawing without starting a view animation.
    var staticContent = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var revealStart: Date?
    @State private var swingUp = false
    @State private var breathUp = false

    private var field: SkyPlate { plate ?? .orion }
    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            if grain, let grainImage = Self.grain {
                Image(uiImage: grainImage)
                    .resizable(resizingMode: .tile)
                    .opacity(dark ? 0.035 : 0.05)
                    .blendMode(dark ? .screen : .multiply)
                    .allowsHitTesting(false)
            }

            TimelineView(.animation(paused: revealStart == nil)) { timeline in
                Canvas(rendersAsynchronously: !staticContent) { context, size in
                    draw(in: &context, size: size, progress: revealProgress(at: timeline.date))
                }
            }
            // The lower plate breathes out of step with the top one.
            .offset(y: (breath - 0.5) * 8)
            .opacity(0.84 + 0.16 * breath)
            // Pivot far above and to the left: a small rotation reads as the sky turning.
            .rotationEffect(.degrees(swingUp ? 1 : -1), anchor: UnitPoint(x: -0.4, y: -0.9))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: start)
    }

    private var breath: CGFloat {
        let b: CGFloat = breathUp ? 1 : 0
        return placement.isLower ? 1 - b : b
    }

    /// The one-time reveal: 0 to 1 over 2.8 s from [revealStart]; 1 once it has run (nil start).
    private func revealProgress(at date: Date) -> CGFloat {
        guard let start = revealStart else { return 1 }
        let p = CGFloat(date.timeIntervalSince(start) / 2.8)
        if p >= 1 {
            DispatchQueue.main.async { revealStart = nil }
            return 1
        }
        return max(0, p)
    }

    private func start() {
        if !reduceMotion, !staticContent, !SkyCharts.hasRevealed(field.rawValue), SkyCharts.chart(field.rawValue) != nil {
            SkyCharts.markRevealed(field.rawValue)
            revealStart = .now
        }
        guard !reduceMotion, !staticContent else {
            swingUp = false
            return
        }
        // Compose's FastOutSlowInEasing, reversing: 60 s for the swing, 7 s for the breath.
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 60).repeatForever(autoreverses: true)) {
            swingUp = true
        }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 7).repeatForever(autoreverses: true)) {
            breathUp = true
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, progress p: CGFloat) {
        guard let chart = SkyCharts.chart(field.rawValue) else { return }
        let ink = Color.skyInk
        let w = size.width
        let pw = w * placement.widthFraction
        let left = placement.alignX * (w - pw) + placement.offsetX * pw
        let top = placement.topFraction * size.height + placement.topOffset
        func x(_ u: Float) -> CGFloat { left + CGFloat(u) * pw }
        func y(_ v: Float) -> CGFloat { top + CGFloat(v) * pw }
        let k = min(max(intensity, 0), 1.5)

        // 1. The rest of the sky, fading in.
        let fieldAlpha = (dark ? 0.15 : 0.13) * k * SkyEasing.reveal(min(max(p / 0.6, 0), 1))
        if fieldAlpha > 0.001 {
            var path = Path()
            let l = chart.lines
            for i in stride(from: 0, to: l.count - 3, by: 4) {
                path.move(to: CGPoint(x: x(l[i]), y: y(l[i + 1])))
                path.addLine(to: CGPoint(x: x(l[i + 2]), y: y(l[i + 3])))
            }
            context.stroke(path, with: .color(ink.opacity(fieldAlpha)), lineWidth: 0.7)
        }

        // 2. The engraving.
        if let plate, let image = plate.image(dark: dark) {
            let plateAlpha = (dark ? 0.24 : 0.27) * k * SkyEasing.reveal(min(max((p - 0.35) / 0.65, 0), 1))
            if plateAlpha > 0.001 {
                let ph = pw * image.size.height / image.size.width
                var resolved = context.resolve(Image(uiImage: image).renderingMode(.template))
                resolved.shading = .color(ink)
                var layer = context
                layer.opacity = plateAlpha
                layer.draw(resolved, in: CGRect(x: left, y: top, width: pw, height: ph))
            }
        }

        // 3. The constellation's own lines, traced.
        let ownAlpha = (dark ? 0.44 : 0.40) * k
        let traced = CGFloat(chart.ownTotal) * SkyEasing.reveal(min(max(p / 0.7, 0), 1))
        var own = Path()
        var walked: CGFloat = 0
        let o = chart.own
        var j = 0
        while j < o.count - 3, walked < traced {
            let sx = x(o[j]), sy = y(o[j + 1]), ex = x(o[j + 2]), ey = y(o[j + 3])
            let len = CGFloat(chart.ownLengths[j / 4])
            let f = min((traced - walked) / len, 1)
            own.move(to: CGPoint(x: sx, y: sy))
            own.addLine(to: CGPoint(x: sx + (ex - sx) * f, y: sy + (ey - sy) * f))
            walked += len
            j += 4
        }
        context.stroke(own, with: .color(ink.opacity(ownAlpha)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))

        // 4. Stars, brightest first.
        let s = chart.stars
        for n in stride(from: 0, to: s.count - 2, by: 3) {
            let m = CGFloat(s[n + 2])
            let appear = min(max((p * 1.5 - (m + 1.5) / 7) * 3, 0), 1)
            guard appear > 0 else { continue }
            let r = max(0.55, (5.6 - m) * 0.42)
            let a = (0.30 + 0.45 * min(max((5.2 - m) / 4, 0), 1)) * k * appear
            let cx = x(s[n]), cy = y(s[n + 1])
            context.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(ink.opacity(a)))
        }
    }

    private static let grain: UIImage? = Bundle.main.path(forResource: "paper_grain", ofType: "webp")
        .flatMap(UIImage.init(contentsOfFile:))
}

/// The lower half of a page: a quieter companion constellation near the foot over a faint warm
/// glow rising from the bottom edge, so a tall screen never ends in bare paper (Android: LowerSky).
struct LowerSky: View {
    var plate: SkyPlate
    var placement: SkyPlacement = .footerStart
    var intensity: CGFloat = 0.55

    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.48),
                    .init(color: Color.skyGlow.opacity(0.55), location: 0.82),
                    .init(color: .skyGlow, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            EngravedSky(plate: plate, placement: placement, intensity: intensity, grain: false)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A soft colour from the top of the page in the element of the plate's sign, fading out by three
/// quarters of the way down (Android: HomeBackdrop.elementWash). Companion plates get parchment.
struct ElementWash: View {
    var plate: SkyPlate?

    @Environment(\.colorScheme) private var colorScheme

    private var wash: Color {
        let (day, night): (UInt32, UInt32) = switch plate {
        case .aries, .leo, .sagittarius: (0xE2B49A, 0x7A3B24)
        case .taurus, .virgo, .capricorn: (0xC9D2B4, 0x3F4A2C)
        case .gemini, .libra, .aquarius: (0xBFCCDD, 0x2C3B55)
        case .cancer, .scorpio, .pisces: (0xB9D0CF, 0x1E4146)
        default: (0xE6D9C3, 0x3A3024)
        }
        let dark = colorScheme == .dark
        let rgb = dark ? night : day
        return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
            .opacity(dark ? 0.30 : 0.32)
    }

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: wash, location: 0),
                .init(color: wash.opacity(0.35), location: 0.42),
                .init(color: .clear, location: 0.75),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
