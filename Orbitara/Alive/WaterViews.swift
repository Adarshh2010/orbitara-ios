import SwiftUI

/// The water's surface across [size]: everything under a wave that rests at [level].
private func water(_ size: CGSize, level: CGFloat, swell: CGFloat, waves: CGFloat, phase: CGFloat, lift: CGFloat = 0) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: 0, y: size.height))
    path.addLine(to: CGPoint(x: 0, y: level + lift))
    var x: CGFloat = 0
    while x <= size.width {
        path.addLine(to: CGPoint(x: x, y: level + lift + swell * sin(x / size.width * 2 * .pi * waves + phase)))
        x += 2
    }
    path.addLine(to: CGPoint(x: size.width, y: size.height))
    path.closeSubpath()
    return path
}

/// A small round of water that rises to [percent] and keeps moving, with the number in ink above
/// the waterline and in paper under it (Android: WaterCircle.kt). [order] staggers a row of them.
struct WaterCircle: View {
    let percent: Int
    let color: Color
    var size: CGFloat = 54
    var order = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var visible = false
    @State private var risen = 0.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || !OrbitaraMotion.ambient(reduced: reduceMotion))) { timeline in
            let flow = OrbitaraMotion.ambient(reduced: reduceMotion) ? OrbitaraMotion.cycle(timeline.date, seconds: 5.2) : 0.2
            WaterDisc(percent: percent, color: color, flow: flow, order: order, dark: colorScheme == .dark, rise: reduceMotion ? 1 : risen)
        }
        .frame(width: size, height: size)
        .onScreen($visible)
        .onChange(of: visible, initial: true) {
            guard visible, risen == 0 else { return }
            withAnimation(.timingCurve(0.3, 0.1, 0.15, 1, duration: 2.2).delay(0.15 + Double(order) * 0.14)) { risen = 1 }
        }
        .accessibilityHidden(true)
    }
}

private struct WaterDisc: View, Animatable {
    let percent: Int
    let color: Color
    let flow: Double
    let order: Int
    let dark: Bool
    var rise: Double
    var animatableData: Double { get { rise } set { rise = newValue } }

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2), r = min(size.width, size.height) / 2 - 1.2
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            // The waterline always shows: a nearly full round is still water, not a button.
            let amount = (0.06 + 0.80 * Double(percent) / 100) * rise
            let level = c.y + r - 2 * r * amount
            let swell = 2.4 * (0.35 + 0.65 * sin(.pi * min(max(amount, 0.05), 0.95)))
            let phase = flow * 2 * .pi + Double(order) * 1.3
            func number(_ ink: Color) -> Text {
                Text("\(Int(Double(percent) * rise + 0.5))").font(OrbitaraFont.custom(.serif, .medium, size: 18).monospacedDigit()).foregroundColor(ink)
            }
            // By night the pastel would glow like candy: the water is its deep shade and the rim keeps the light one.
            func pour(_ path: Path, _ opacity: Double, in layer: GraphicsContext) {
                var layer = layer
                layer.opacity = opacity
                layer.fill(path, with: .color(color))
                // Calmed toward the page's ink by day, so five of them read as one set.
                layer.fill(path, with: .color(dark ? Color.canvas.opacity(0.5) : Color.ink.opacity(0.22)))
            }
            context.draw(number(.ink), at: c)
            let front = water(size, level: level, swell: swell, waves: 1.1, phase: phase)
            context.drawLayer { layer in
                layer.clip(to: disc)
                pour(water(size, level: level, swell: swell, waves: 1.1, phase: phase + 2.1, lift: -1.6), 0.4, in: layer)
                pour(front, 1, in: layer)
                layer.clip(to: front)
                layer.draw(number(dark ? .ink : .canvas), at: c)
            }
            context.stroke(disc, with: .color(color.opacity(dark ? 0.7 : 0.55)), lineWidth: 1)
        }
    }
}

/// The match as a heart with something living in it: two gold lines leave the cleft, one for each
/// person, and meet at the point; then it fills to their score and the surface keeps moving
/// (Android: LivingHeart.kt). Flat colour, nothing overshoots.
struct LivingHeart: View {
    let score: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var traced = 0.0
    @State private var filled = 0.0
    @State private var met = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || !OrbitaraMotion.ambient(reduced: reduceMotion))) { timeline in
            let flow = OrbitaraMotion.ambient(reduced: reduceMotion) ? OrbitaraMotion.cycle(timeline.date, seconds: 6.5) : 0.18
            HeartOfWater(score: score, flow: flow, trace: reduceMotion ? 1 : traced, fill: reduceMotion ? 1 : filled)
        }
        .frame(width: 252, height: 232)
        .onScreen($visible)
        .onChange(of: visible, initial: true) {
            guard visible, traced == 0, !reduceMotion else { return }
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.9).delay(0.2)) { traced = 1 } completion: {
                met += 1
                withAnimation(.timingCurve(0.3, 0.1, 0.15, 1, duration: 3.2)) { filled = 1 }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: met)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(score) out of 100")
    }
}

private struct HeartOfWater: View, Animatable {
    let score: Int
    let flow: Double
    var trace: Double
    var fill: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(trace, fill) }
        set { trace = newValue.first; fill = newValue.second }
    }

    /// Read on the rose in both themes.
    private static let ivory = Color(red: 0.98, green: 0.953, blue: 0.918)

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 5, w = size.width - 10, h = size.height - 10
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: inset + w * x, y: inset + h * y) }
            // One side from the cleft to the point; the other is its mirror.
            func side(_ mirror: Bool) -> Path {
                func m(_ x: CGFloat) -> CGFloat { mirror ? 1 - x : x }
                var path = Path()
                path.move(to: p(0.5, 0.23))
                path.addCurve(to: p(m(0.22), 0.015), control1: p(m(0.44), 0.07), control2: p(m(0.31), 0))
                path.addCurve(to: p(m(0.015), 0.34), control1: p(m(0.07), 0.035), control2: p(m(-0.01), 0.17))
                path.addCurve(to: p(0.5, 1), control1: p(m(0.05), 0.56), control2: p(m(0.29), 0.75))
                return path
            }
            var whole = side(false)
            whole.addCurve(to: p(0.985, 0.34), control1: p(0.71, 0.75), control2: p(0.95, 0.56))
            whole.addCurve(to: p(0.78, 0.015), control1: p(1.01, 0.17), control2: p(0.93, 0.035))
            whole.addCurve(to: p(0.5, 0.23), control1: p(0.69, 0), control2: p(0.56, 0.07))
            whole.closeSubpath()

            let amount = Double(min(max(score, 0), 100)) / 100 * fill
            let level = inset + h - h * 0.985 * amount
            // The waves settle as the heart nears full or empty, so the surface never spills.
            let swell = 5.5 * (sin(.pi * min(max(amount, 0.06), 0.94)) * 0.6 + 0.4)
            let phase = flow * 2 * .pi
            let numberAt = CGPoint(x: size.width / 2, y: inset + h * 0.43), captionAt = CGPoint(x: size.width / 2, y: inset + h * 0.63)
            func words(_ ink: Color, _ quiet: Color, in layer: inout GraphicsContext) {
                layer.draw(Text("\(Int(Double(score) * fill))").font(OrbitaraFont.custom(.serif, .medium, size: 72).monospacedDigit()).foregroundColor(ink), at: numberAt)
                layer.draw(Text("out of 100").font(OrbitaraFont.sans(13)).foregroundColor(quiet), at: captionAt)
            }
            context.drawLayer { layer in
                layer.opacity = min(max((trace - 0.6) / 0.4, 0), 1)
                words(.ink, .inkSecondary, in: &layer)
            }
            if fill > 0 {
                let front = water(size, level: level, swell: swell, waves: 1.35, phase: phase)
                context.drawLayer { layer in
                    layer.clip(to: whole)
                    layer.fill(water(size, level: level, swell: swell, waves: 1.35, phase: phase + 2.1, lift: -3), with: .color(Color.matchRose.opacity(0.32)))
                    layer.fill(front, with: .color(.matchRose))
                    layer.clip(to: front)
                    words(Self.ivory, Self.ivory, in: &layer)
                }
            }
            let line = StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
            for path in [side(false), side(true)] where trace > 0 {
                let drawn = path.trimmedPath(from: 0, to: trace)
                context.stroke(drawn, with: .color(.gold), style: line)
                if trace < 0.995, let tip = drawn.currentPoint {
                    context.fill(Path(ellipseIn: CGRect(x: tip.x - 3, y: tip.y - 3, width: 6, height: 6)), with: .color(.gold))
                }
            }
        }
    }
}

extension Color {
    /// The match's accent: the same deep rose as Love on Today, never a bright pink.
    static let matchRose = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0xB2 / 255, green: 0x54 / 255, blue: 0x5A / 255, alpha: 1)
        : UIColor(red: 0xA8 / 255, green: 0x51 / 255, blue: 0x4F / 255, alpha: 1) })
}

/// A hairline with the colour drawn along it as far as the score, one after another, the number
/// counting along (Android: SoftFacetBar, ScoreLine).
struct ScoreLine: View {
    let label: String
    let score: Int
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var drawn = 0.0

    var body: some View {
        ScoreLineFace(label: label, score: score, drawn: reduceMotion ? 1 : drawn)
            .onScreen($visible)
            .onChange(of: visible, initial: true) {
                guard visible, drawn == 0 else { return }
                withAnimation(.timingCurve(0.3, 0.1, 0.15, 1, duration: 1.7).delay(Double(order) * 0.18)) { drawn = 1 }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label), \(score) percent")
    }
}

private struct ScoreLineFace: View, Animatable {
    let label: String
    let score: Int
    var drawn: Double
    var animatableData: Double { get { drawn } set { drawn = newValue } }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(label).textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                Spacer()
                Text("\(Int(Double(score) * drawn))%").textStyle(.todayBody).monospacedDigit().foregroundStyle(.inkSecondary)
            }
            Canvas { context, size in
                let y = size.height / 2, end = size.width * Double(score) / 100 * drawn
                func line(to x: CGFloat) -> Path { Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: x, y: y)) } }
                context.stroke(line(to: size.width), with: .color(.hairline), lineWidth: 1)
                context.stroke(line(to: end), with: .color(.matchRose), lineWidth: 1.6)
                context.fill(Path(ellipseIn: CGRect(x: end - 3, y: y - 3, width: 6, height: 6)), with: .color(.matchRose))
            }
            .frame(height: 8)
        }
    }
}
