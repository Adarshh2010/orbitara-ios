import OrbitaraCore
import SwiftUI

/// Tonight's Moon (Android: ui/home/today/MoonPhase.kt MoonCard, MoonRealWorld.kt): the real Moon
/// shaded to tonight's phase, where it is in the cycle, what it means in real life and in
/// tradition, and a way to ask what it means for the reader. Rise and set only with a real horizon.
struct MoonCardView: View {
    let sky: LocalMoonSky?
    var onAsk: (String) -> Void = { _ in }
    var onHistory: () -> Void = {}

    private static let synodicMonth = 29.530588853

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Eyebrow("Tonight's moon")
                Spacer()
                Button("Last 7 nights", action: onHistory)
                    .textStyle(.todayCaption).tint(.gold).frame(minHeight: 44)
            }
            .padding(.bottom, 18)

            if let sky {
                content(sky)
            } else {
                HStack(spacing: 20) {
                    Circle().fill(Color.inkMuted.opacity(0.14)).frame(width: 96, height: 96)
                    SkeletonLines(lines: 3)
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ sky: LocalMoonSky) -> some View {
        let waxing = sky.isWaxing ? "growing" : "shrinking"
        HStack(spacing: 20) {
            MoonPhaseDisc(fraction: sky.illuminatedFraction, waxing: sky.isWaxing)
                .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 0) {
                Text(sky.phaseName)
                    .textStyle(.heroHeadline.size(30, lineHeight: 35))
                    .foregroundStyle(.ink)
                Text("\(sky.illuminatedPercent)% lit · \(waxing) · day \(Self.lunarDay(sky.ageDays))")
                    .textStyle(.todayCaption.size(14))
                    .foregroundStyle(.inkSecondary)
                    .padding(.top, 6)
                if !sky.moonSignWestern.isEmpty {
                    // "Moon in Capricorn until 4:12 PM tomorrow": the sign with the minute it ends.
                    let stay = MoonStay.current().flatMap { $0.sign == sky.moonSignWestern ? " " + MoonStay.untilPhrase($0.leaves) : nil } ?? ""
                    Text("Moon in \(sky.moonSignWestern)\(stay)")
                        .textStyle(.todayCaption.size(14))
                        .foregroundStyle(.inkSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)

        LunarCycleTrack(position: min(max(sky.ageDays / Self.synodicMonth, 0), 1))
            .padding(.top, 22)

        realLife(sky)
            .padding(.top, 20)

        SecondaryPill(title: "How does this Moon affect me?") {
            var q = "Tonight's Moon is \(sky.phaseName.lowercased())"
            if !sky.moonSignWestern.isEmpty { q += " in \(sky.moonSignWestern)" }
            q += ". How does it affect me, and what should I do with it?"
            onAsk(q)
        }
        .padding(.top, 20)

        SkyLiveControl(target: "moon").padding(.top, 14)

        if !sky.placeLabel.isEmpty, sky.moonrise != nil || sky.moonset != nil {
            Hairline().padding(.top, 18)
            HStack {
                riseSet("Moonrise", sky.moonrise)
                riseSet("Moonset", sky.moonset)
            }
            .padding(.top, 14)
            Text("Estimated near \(sky.placeLabel)")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkSecondary)
                .padding(.top, 8)
        }
    }

    private func riseSet(_ label: String, _ time: Kotlinx_datetimeLocalTime?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .textStyle(.todayCaption.size(10).tracking(1.4))
                .foregroundStyle(.inkMuted)
            Text(time.map { Self.format(hour: Int($0.hour), minute: Int($0.minute)) } ?? "—")
                .textStyle(.todayBody.weight(.medium))
                .foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func realLife(_ sky: LocalMoonSky) -> some View {
        let meaning = Self.meaning(sky)
        return VStack(alignment: .leading, spacing: 0) {
            Text("IN REAL LIFE")
                .textStyle(.eyebrow.size(10))
                .foregroundStyle(.gold)
            Text(meaning.realLife)
                .textStyle(.todayCaption.size(14, lineHeight: 20))
                .foregroundStyle(.ink)
                .padding(.top, 6)
            HStack(alignment: .top, spacing: 10) {
                Rectangle().fill(Color.gold.opacity(0.6)).frame(width: 1.5, height: 30).padding(.top, 3)
                Text(meaning.tradition)
                    .textStyle(.todayCaption.size(13, lineHeight: 18))
                    .foregroundStyle(.inkSecondary)
            }
            .padding(.top, 10)
        }
    }

    private static func lunarDay(_ age: Double) -> Int { min(max(Int(max(age, 0) + 1), 1), 30) }

    private static func format(hour: Int, minute: Int) -> String {
        var c = DateComponents()
        c.hour = hour
        c.minute = minute
        guard let date = Calendar.current.date(from: c) else { return "—" }
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }

    private static func meaning(_ sky: LocalMoonSky) -> (realLife: String, tradition: String) {
        let pct = Int(sky.illuminatedPercent)
        if pct <= 6 {
            return ("The darkest nights of the month. Away from city lights, this is the best time to see stars and the Milky Way. Tides also run higher than usual around the new Moon.",
                    "A new Moon is traditionally the time to set an intention for the month ahead.")
        }
        if pct >= 94 {
            return ("A large 2021 study (Science Advances) found people go to bed later and sleep less on the nights leading up to a full Moon. If you feel wired tonight, that is common. Tides run higher around the full Moon too.",
                    "A full Moon is traditionally for finishing, celebrating and letting go.")
        }
        if sky.isWaxing, pct >= 70 {
            return ("The Moon is bright and up for most of the evening. The 2021 sleep study found the nights before a full Moon are when people tend to sleep later and less, so protect your bedtime.",
                    "The days before a full Moon are traditionally for refining and finishing what you started.")
        }
        if sky.isWaxing {
            return ("A growing Moon sits in the evening sky after sunset and sets a little later each night, about 50 minutes on average.",
                    "A waxing Moon is traditionally the time to build, begin and say yes.")
        }
        return ("A shrinking Moon rises later each night, about 50 minutes on average, so it is mostly a late-night and morning sight now.",
                "A waning Moon is traditionally for clearing out, resting and reviewing.")
    }
}

/// The real Moon (the photograph Android uses), with the unlit part shaded for tonight's phase.
/// The shadow eases in once.
struct MoonPhaseDisc: View {
    let fraction: Double
    let waxing: Bool
    var animated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    private static let photo: UIImage? = Bundle.main.path(forResource: "real_moon_hd", ofType: "webp").flatMap(UIImage.init(contentsOfFile:))

    var body: some View {
        PhaseShadowedMoon(fraction: reduceMotion || !animated ? fraction : shown, waxing: waxing, photo: Self.photo)
            .onChange(of: fraction, initial: true) { _, value in
                withAnimation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion || !animated)) { shown = value }
            }
            .accessibilityHidden(true)
    }
}

private struct PhaseShadowedMoon: View, Animatable {
    var fraction: Double
    let waxing: Bool
    let photo: UIImage?

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let r = min(size.width, size.height) / 2
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            context.clip(to: disc)
            if let photo {
                context.draw(Image(uiImage: photo), in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            }
            context.fill(disc, with: .radialGradient(
                Gradient(stops: [.init(color: .clear, location: 0.6), .init(color: .black.opacity(0.34), location: 1)]),
                center: c, startRadius: 0, endRadius: r
            ))
            var shadow = Self.shadowPath(center: c, r: r, fraction: min(max(fraction, 0), 1))
            if !waxing {
                shadow = shadow.applying(CGAffineTransform(translationX: c.x, y: 0).scaledBy(x: -1, y: 1).translatedBy(x: -c.x, y: 0))
            }
            let night = Color(red: 0x04 / 255, green: 0x04 / 255, blue: 0x06 / 255)
            context.fill(shadow, with: .color(night.opacity(0.9)))
            context.stroke(shadow, with: .color(night.opacity(0.32)), style: StrokeStyle(lineWidth: r * 0.09, lineCap: .round))
        }
    }

    /// The unlit part for a waxing Moon: the left half of the disc, closed by half an ellipse whose
    /// width follows the lit fraction (bulging right before first quarter, left after it).
    static func shadowPath(center c: CGPoint, r: CGFloat, fraction: Double) -> Path {
        let ex = r * abs(1 - 2 * CGFloat(fraction))
        var p = Path()
        let steps = 48
        // Top, round the left edge, to the bottom (screen angles -90° to -270°).
        for i in 0 ... steps {
            let a = -Double.pi / 2 - Double.pi * Double(i) / Double(steps)
            let point = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        // Back up through the terminator: right of centre before first quarter, left after it.
        let side: CGFloat = fraction < 0.5 ? 1 : -1
        for i in 0 ... steps {
            let t = Double.pi * Double(i) / Double(steps) // bottom back to top
            p.addLine(to: CGPoint(x: c.x + side * ex * CGFloat(sin(t)), y: c.y + r * CGFloat(cos(t))))
        }
        p.closeSubpath()
        return p
    }
}

/// Where tonight sits in the cycle: New, Full, New, with the quarters ticked.
private struct LunarCycleTrack: View {
    let position: Double

    var body: some View {
        VStack(spacing: 8) {
            Canvas { context, size in
                let y = size.height / 2
                let p = CGFloat(position)
                func line(_ from: CGFloat, _ to: CGFloat) -> Path {
                    var path = Path()
                    path.move(to: CGPoint(x: from, y: y))
                    path.addLine(to: CGPoint(x: to, y: y))
                    return path
                }
                let style = StrokeStyle(lineWidth: 1.2, lineCap: .round)
                context.stroke(line(0, size.width), with: .color(Color.inkMuted.opacity(0.28)), style: style)
                context.stroke(line(0, size.width * p), with: .color(Color.gold.opacity(0.75)), style: style)
                for f in [0, 0.25, 0.5, 0.75, 1] as [CGFloat] {
                    let half: CGFloat = f == 0.5 ? 5 : 3
                    let x = min(max(size.width * f, 0.6), size.width - 0.6)
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: y - half))
                    tick.addLine(to: CGPoint(x: x, y: y + half))
                    context.stroke(tick, with: .color(f <= p ? Color.gold : Color.inkMuted.opacity(0.5)), style: style)
                }
                let here = CGPoint(x: size.width * p, y: y)
                context.fill(Path(ellipseIn: CGRect(x: here.x - 5, y: here.y - 5, width: 10, height: 10)), with: .color(.canvas))
                context.stroke(Path(ellipseIn: CGRect(x: here.x - 4.5, y: here.y - 4.5, width: 9, height: 9)), with: .color(.gold), lineWidth: 1.4)
            }
            .frame(height: 14)
            HStack {
                Text("New")
                Spacer()
                Text("Full")
                Spacer()
                Text("New")
            }
            .textStyle(.todayCaption.size(11))
            .foregroundStyle(.inkMuted)
        }
        .accessibilityHidden(true)
    }
}
