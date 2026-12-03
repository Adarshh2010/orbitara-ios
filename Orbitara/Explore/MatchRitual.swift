import OrbitaraCore
import SwiftUI

/// The moment between Check and the reading, about six seconds in four true lines: each person's
/// circle draws itself with their constellation inside, the two draw together, and the sky they
/// share fills with gold (Android: MatchRitual.kt). A tap skips it; Reduce Motion never shows it.
struct MatchRitual: View {
    let yourSign: String
    let theirSign: String
    let onDone: () -> Void

    @State private var started = Date.now
    @State private var step = 0
    @State private var locked = 0
    @State private var finished = false

    private var lines: [String] {
        func element(_ sign: String) -> String? {
            ZodiacDataKt.zodiacSigns.first { $0.name.caseInsensitiveCompare(sign) == .orderedSame }?.element.lowercased()
        }
        let middle: String = if let a = element(yourSign), let b = element(theirSign) {
            a == b ? "Both \(a) signs" : "\(a.prefix(1).uppercased() + a.dropFirst()) meets \(b)"
        } else { "Two skies, side by side" }
        return ["Your Sun in \(yourSign)", "Their Sun in \(theirSign)", middle, "\(yourSign) and \(theirSign)"]
    }

    var body: some View {
        TimelineView(.animation(paused: finished)) { timeline in
            let t = timeline.date.timeIntervalSince(started)
            let yours = Self.emphasized.value(at: Self.part(t, from: 0, for: 1.4))
            let theirs = Self.emphasized.value(at: Self.part(t, from: 1.4, for: 1.4))
            let meet = Self.decelerate.value(at: Self.part(t, from: 2.8, for: 1.4))
            let lens = Self.decelerate.value(at: Self.part(t, from: 4.2, for: 0.8))
            VStack(spacing: 0) {
                circles(yours: yours, theirs: theirs, meet: meet, lens: lens)
                ZStack {
                    Text(lines[step])
                        .textStyle(.ritual.size(24, lineHeight: 32)).foregroundStyle(.ink)
                        .multilineTextAlignment(.center)
                        .id(step).transition(.opacity)
                }
                .frame(maxWidth: .infinity).padding(.top, 20)
                Text("Where your two skies overlap")
                    .textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    .opacity(lens).padding(.top, 6)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .sensoryFeedback(.impact(weight: .light), trigger: locked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(yourSign) and \(theirSign): where your two skies overlap")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Skips to your reading")
        .accessibilityAction(.default, finish)
        .task {
            started = .now
            for (next, wait) in [(1, 1.4), (2, 1.4), (3, 1.4)] {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                withAnimation(.easeOut(duration: 0.4)) { step = next }
                if next == 3 { locked += 1 }
            }
            do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onDone()
    }

    private static let emphasized = UnitCurve.bezier(startControlPoint: .init(x: 0.2, y: 0), endControlPoint: .init(x: 0, y: 1))
    private static let decelerate = UnitCurve.bezier(startControlPoint: .init(x: 0.05, y: 0.7), endControlPoint: .init(x: 0.1, y: 1))

    private static func part(_ t: Double, from start: Double, for length: Double) -> Double {
        min(max((t - start) / length, 0), 1)
    }

    private func circles(yours: Double, theirs: Double, meet: Double, lens: Double) -> some View {
        let size = CGSize(width: 300, height: 204)
        let r = size.height * 0.34
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        // Apart they just touch at the centre; together they overlap by a third.
        let offset = r * (1.18 + (0.62 - 1.18) * meet)
        let a = CGPoint(x: mid.x - offset, y: mid.y), b = CGPoint(x: mid.x + offset, y: mid.y)
        return ZStack {
            Canvas { context, _ in
                func disc(_ c: CGPoint) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
                if lens > 0 { context.fill(disc(a).intersection(disc(b)), with: .color(Color.gold.opacity(0.22 * lens))) }
                func trace(_ c: CGPoint, _ amount: Double, clockwise: Bool) {
                    guard amount > 0 else { return }
                    let end = Angle.degrees(-90 + (clockwise ? 360 : -360) * amount)
                    var path = Path()
                    path.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: end, clockwise: !clockwise)
                    context.stroke(amount >= 1 ? disc(c) : path, with: .color(.ink), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    // The pen point at the end of each trace, gone once its circle closes.
                    if amount > 0.01, amount < 0.99 {
                        let p = CGPoint(x: c.x + r * cos(end.radians), y: c.y + r * sin(end.radians))
                        context.fill(Path(ellipseIn: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2)), with: .color(.ink))
                    }
                }
                trace(a, yours, clockwise: true)
                trace(b, theirs, clockwise: false)
            }
            // Each constellation comes up inside its circle and travels with it.
            plate(yourSign, amount: yours, r: r).position(a)
            plate(theirSign, amount: theirs, r: r).position(b)
        }
        .frame(width: size.width, height: size.height)
    }

    private func plate(_ sign: String, amount: Double, r: CGFloat) -> some View {
        FeatureEngraving(name: sign.lowercased())
            .frame(width: r * 1.45, height: r * 1.45)
            .opacity(0.8 * amount)
    }
}
