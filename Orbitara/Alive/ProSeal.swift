import SwiftUI

/// The golden badge. [drawn] runs 0 to 1 when it is made in front of the reader: the edge is
/// traced, the gold fills it, the tick is written (Android: ProSeal.kt). Whole at rest.
struct ProSeal: View, Animatable {
    var size: CGFloat = 20
    var drawn = 1.0
    var animatableData: Double { get { drawn } set { drawn = newValue } }

    var body: some View {
        Canvas { context, canvas in
            let c = CGPoint(x: canvas.width / 2, y: canvas.height / 2), r = min(canvas.width, canvas.height) / 2
            var rosette = Path()
            for step in 0 ... 180 {
                let a = Double(step) / 180 * 2 * .pi - .pi / 2
                let d = r * (1 - 0.085 * (1 - cos(a * 12)) / 2)
                let point = CGPoint(x: c.x + d * cos(a), y: c.y + d * sin(a))
                if step == 0 { rosette.move(to: point) } else { rosette.addLine(to: point) }
            }
            rosette.closeSubpath()
            var tick = Path()
            tick.move(to: CGPoint(x: c.x - r * 0.36, y: c.y + r * 0.02))
            tick.addLine(to: CGPoint(x: c.x - r * 0.08, y: c.y + r * 0.30))
            tick.addLine(to: CGPoint(x: c.x + r * 0.40, y: c.y - r * 0.26))
            func part(_ from: Double, _ length: Double) -> Double { min(max((drawn - from) / length, 0), 1) }
            let edge = part(0, 0.5), fill = part(0.38, 0.3), write = part(0.66, 0.34)
            if fill < 1, edge > 0 {
                context.stroke(rosette.trimmedPath(from: 0, to: edge), with: .color(.gold), style: StrokeStyle(lineWidth: r * 0.05, lineCap: .round, lineJoin: .round))
            }
            if fill > 0 { context.fill(rosette, with: .color(Color.gold.opacity(fill))) }
            if write > 0 {
                context.stroke(tick.trimmedPath(from: 0, to: write), with: .color(.canvas), style: StrokeStyle(lineWidth: r * 0.17, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Orbitara Pro")
    }
}

/// The words of one Pro benefit, with the gold seal after the badge line.
struct ProBenefitText: View {
    let item: String

    var body: some View {
        HStack(spacing: 10) {
            Text(item)
            if item == ProBenefits.badge { ProSeal(size: 22).accessibilityHidden(true) }
        }
    }
}
