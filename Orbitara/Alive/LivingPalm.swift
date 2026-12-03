import SwiftUI

/// The gold and paper of the palmist's plate, the same by day and by night.
enum PalmPlate {
    static let gold = Color(red: 0x9A / 255, green: 0x72 / 255, blue: 0x20 / 255)
    static let paper = Color(red: 0xF5 / 255, green: 0xEF / 255, blue: 0xE3 / 255)
}

extension View {
    /// A photograph printed as the old plate is: ink for the shadows, paper for the light.
    func plateTone() -> some View {
        grayscale(1).colorMultiply(PalmPlate.paper).contrast(1.1).brightness(-0.03)
    }
}

/// A palmist's plate of the 1600s (engraved by F. H. van Houe; public domain) in the page's own
/// ink. The life, head and heart lines are traced in gold over the printed ones, one after another,
/// and then a point of gold keeps travelling along them (Android: LivingPalm.kt).
struct LivingPalm: View {
    var width: CGFloat = 220
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var inked = 0.0
    @State private var traced = 0.0
    @State private var finished = false

    private static let plate: UIImage? = Bundle.main.path(forResource: "photo_palm", ofType: "webp")
        .flatMap(UIImage.init(contentsOfFile:))?.withRenderingMode(.alwaysTemplate)

    var body: some View {
        ZStack {
            if let plate = Self.plate {
                Image(uiImage: plate).resizable().foregroundStyle(.ink).opacity(0.92 * (reduceMotion ? 1 : inked))
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || !finished || !OrbitaraMotion.ambient(reduced: reduceMotion))) { timeline in
                PalmTraces(traced: reduceMotion ? 3 : traced,
                           travel: finished && OrbitaraMotion.ambient(reduced: reduceMotion) ? OrbitaraMotion.cycle(timeline.date, seconds: 12) : nil)
            }
        }
        .frame(width: width, height: width * 1304 / 820)
        .onScreen($visible)
        .task(id: visible) {
            guard visible, !finished, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2)) { inked = 1 }
            do {
                try await Task.sleep(for: .seconds(1.2))
                // Life, then head, then heart, each drawn at a hand's own pace.
                for line in 1 ... 3 {
                    withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.5)) { traced = Double(line) }
                    try await Task.sleep(for: .seconds(1.5))
                }
            } catch { return }
            finished = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("An engraved palm with its life, head and heart lines")
    }
}

private struct PalmTraces: View, Animatable {
    var traced: Double
    let travel: Double?
    var animatableData: Double { get { traced } set { traced = newValue } }

    var body: some View {
        Canvas { context, size in
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: size.width * x / 650, y: size.height * y / 1034) }
            var life = Path()
            life.move(to: at(442, 548))
            life.addCurve(to: at(246, 700), control1: at(350, 560), control2: at(262, 610))
            life.addCurve(to: at(268, 916), control1: at(238, 770), control2: at(248, 850))
            var head = Path()
            head.move(to: at(420, 518))
            head.addCurve(to: at(42, 642), control1: at(310, 556), control2: at(170, 602))
            var heart = Path()
            heart.move(to: at(326, 460))
            heart.addCurve(to: at(42, 563), control1: at(280, 530), control2: at(190, 572))
            let lines = [life, head, heart]
            func dot(_ point: CGPoint) {
                context.fill(Path(ellipseIn: CGRect(x: point.x - 3.6, y: point.y - 3.6, width: 7.2, height: 7.2)), with: .color(.gold))
            }
            for (n, line) in lines.enumerated() {
                let amount = min(max(traced - Double(n), 0), 1)
                guard amount > 0 else { continue }
                let drawn = line.trimmedPath(from: 0, to: amount)
                context.stroke(drawn, with: .color(.gold), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                if amount < 0.99, let tip = drawn.currentPoint { dot(tip) }
            }
            if let travel {
                let turn = travel * 3, n = min(Int(turn), 2)
                if let point = lines[n].trimmedPath(from: 0, to: max(turn - Double(n), 0.001)).currentPoint { dot(point) }
            }
        }
    }
}

/// The reader's own palm in the plate's ink and paper, each line drawn on in gold; the photograph
/// itself is one tap away (Android: PalmPhotoWithTraces).
struct TracedPalm: View {
    let image: UIImage
    let traces: [PalmReading.Trace]
    let selected: PalmArea?
    let showsLines: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = 0.0

    var body: some View {
        let ordered = PalmArea.allCases.compactMap { area in traces.first { $0.id == area.rawValue } }
        Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
            .overlay {
                Image(uiImage: image).resizable().plateTone()
                    .opacity(showsLines && !traces.isEmpty ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: showsLines)
                    .accessibilityHidden(true)
            }
            .overlay {
                if showsLines {
                    PalmInk(traces: ordered, selected: selected?.rawValue, drawn: reduceMotion ? Double(ordered.count) : drawn).accessibilityHidden(true)
                }
            }
            .onChange(of: ordered.count, initial: true) { _, count in
                guard count > 0, drawn == 0 else { return }
                withAnimation(.linear(duration: 1.1 * Double(count)).delay(0.25)) { drawn = Double(count) }
            }
    }
}

private struct PalmInk: View, Animatable {
    let traces: [PalmReading.Trace]
    let selected: String?
    var drawn: Double
    var animatableData: Double { get { drawn } set { drawn = newValue } }

    var body: some View {
        Canvas { context, size in
            for (n, trace) in traces.enumerated() {
                let t = min(max(drawn - Double(n), 0), 1), amount = t * t * (3 - 2 * t)
                let points = trace.points.filter { $0.count == 2 }.map { CGPoint(x: $0[0] * size.width, y: $0[1] * size.height) }
                guard amount > 0, points.count >= 3 else { continue }
                let path = Self.smooth(points).trimmedPath(from: 0, to: amount)
                let alpha = selected == nil || selected == trace.id ? 1 : 0.3, w = selected == trace.id ? 3.5 : 2.6
                // A hair of paper either side keeps the gold clear of the shadows it crosses.
                context.stroke(path, with: .color(PalmPlate.paper.opacity(0.75 * alpha)), style: StrokeStyle(lineWidth: w * 2, lineCap: .round, lineJoin: .round))
                context.stroke(path, with: .color(PalmPlate.gold.opacity(alpha)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
                if amount < 1, let tip = path.currentPoint {
                    let r = w * 1.5
                    context.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)), with: .color(PalmPlate.gold.opacity(alpha)))
                }
            }
        }
    }

    /// A smooth stroke that still passes through every traced point.
    private static func smooth(_ p: [CGPoint]) -> Path {
        var path = Path()
        path.move(to: p[0])
        for i in 0 ..< p.count - 1 {
            let a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, p.count - 1)]
            path.addCurve(to: c, control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6),
                          control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        return path
    }
}

/// While the photo is read it turns into the plate: ink above a fine gold line, the photo below it.
struct ScanningPalm: View {
    let image: UIImage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !OrbitaraMotion.ambient(reduced: reduceMotion))) { timeline in
            let turn = OrbitaraMotion.cycle(timeline.date, seconds: 13) * 2
            let t = turn < 1 ? turn : 2 - turn
            let sweep = OrbitaraMotion.ambient(reduced: reduceMotion) ? t * t * (3 - 2 * t) : 0.5
            Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        Image(uiImage: image).resizable().plateTone()
                            .mask(alignment: .top) { Rectangle().frame(height: geo.size.height * sweep) }
                        Rectangle().fill(Color.gold).frame(height: 1.4).offset(y: geo.size.height * sweep)
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
