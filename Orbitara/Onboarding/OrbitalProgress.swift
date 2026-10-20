import SwiftUI

/// Progress told as a journey (Android: ui/onboarding/cinematic/OrbitalProgress.kt): a shallow arc
/// of the sky with one small planet travelling along it. Each step is a faint star on the arc;
/// stars behind the planet are lit.
struct OrbitalProgress: View {
    let step: Int
    let steps: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: CGFloat?

    private var target: CGFloat {
        steps > 1 ? CGFloat(min(max(step, 0), steps - 1)) / CGFloat(steps - 1) : 1
    }

    var body: some View {
        OrbitalArc(progress: shown ?? target, steps: steps)
            .frame(height: 22)
            .onAppear { shown = target }
            .onChange(of: target) { _, new in
                if reduceMotion {
                    shown = new
                } else {
                    withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { shown = new }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step + 1) of \(steps)")
    }
}

private struct OrbitalArc: View, Animatable {
    var progress: CGFloat
    let steps: Int

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let radius = w * 1.35
            let center = CGPoint(x: w / 2, y: radius + size.height * 0.3)
            let half = asin((w / 2) / radius)
            let start = -Double.pi / 2 - half
            let sweep = 2 * half
            func point(_ f: CGFloat) -> CGPoint {
                let a = start + sweep * Double(f)
                return CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
            }
            func arc(to f: CGFloat) -> Path {
                var p = Path()
                p.addArc(center: center, radius: radius, startAngle: .radians(start), endAngle: .radians(start + sweep * Double(f)), clockwise: false)
                return p
            }
            context.stroke(arc(to: 1), with: .color(Color.inkSecondary.opacity(0.28)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            context.stroke(arc(to: progress), with: .color(Color.gold.opacity(0.75)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            if steps > 1 {
                for i in 0 ..< steps {
                    let f = CGFloat(i) / CGFloat(steps - 1)
                    let lit = f <= progress + 0.001
                    let r: CGFloat = lit ? 1.9 : 1.5
                    let c = point(f)
                    context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                                 with: .color(lit ? Color.gold : Color.inkSecondary.opacity(0.4)))
                }
            }
            let c = point(progress)
            context.fill(Path(ellipseIn: CGRect(x: c.x - 3.6, y: c.y - 3.6, width: 7.2, height: 7.2)), with: .color(.gold))
        }
    }
}
