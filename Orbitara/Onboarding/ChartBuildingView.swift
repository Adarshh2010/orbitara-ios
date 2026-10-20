import OrbitaraCore
import SwiftUI

/// "Drawing your chart…" (Android: ui/onboarding/CosmicProfileBuildingScreen.kt), then the Big
/// Three. The moment of value: the reader's own chart cast on the phone by the shared engine,
/// its real wheel drawing itself while each step says what was just worked out.
///
/// Android shows a decorative astrolabe here; the iPhone shows the reader's actual wheel.
struct ChartBuildingView: View {
    let profile: UserProfile
    let onNext: () -> Void

    @State private var stepLine = ""
    @State private var stage = 0 // 1 Sun, 2 Moon, 3 Rising
    @State private var wheel: [WheelBody] = []
    @State private var ascendant: Double?
    @State private var sun = ""
    @State private var moon = "—"
    @State private var rising = "—"
    @State private var revealed = false
    @State private var haptic = 0

    var body: some View {
        ZStack {
            if revealed {
                BigThreeRevealView(
                    sun: sun,
                    moon: moon,
                    rising: rising,
                    exactTime: !profile.birthTime.isEmpty,
                    onComplete: onNext
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } else {
                building
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: revealed)
        .sensoryFeedback(.impact(weight: .light), trigger: haptic)
        .task { await build() }
    }

    private var building: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text("Drawing your chart…")
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 36, lineHeight: 44, tracking: 0))
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.center)
                    .padding(.top, 28)

                NatalWheel(bodies: wheel, ascendant: ascendant)
                    .id(wheel.count)
                    .frame(width: 290, height: 290)
                    .padding(.top, 20)

                Text(subline)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 15, lineHeight: 20, tracking: 1.1))
                    .foregroundStyle(Color.gold.opacity(0.85))
                    .lineLimit(1)
                    .padding(.top, 16)

                Text(stepLine)
                    .textStyle(.todayBody.size(15, lineHeight: 20))
                    .foregroundStyle(.inkSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .id(stepLine)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity.combined(with: .offset(y: -10))))
                    .animation(.easeOut(duration: 0.28), value: stepLine)
                    .padding(.top, 18)

                HStack(alignment: .top) {
                    LuminaBadge(label: "Sun", sign: sun, kind: .sun, lit: stage >= 1)
                    LuminaBadge(label: "Moon", sign: moon, kind: .moon, lit: stage >= 2)
                    LuminaBadge(label: "Rising", sign: rising, kind: .rising, lit: stage >= 3)
                }
                .padding(.top, 26)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
        .scrollIndicators(.hidden)
    }

    private var city: String {
        profile.birthPlace.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    }

    private var time: String { profile.birthTime.isEmpty ? "12:00" : profile.birthTime }

    private var dateLine: String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let month = (1 ... 12).contains(profile.birthMonth) ? months[profile.birthMonth - 1] : "Mar"
        return "\(profile.birthDay) \(month) \(profile.birthYear)"
    }

    private var subline: String {
        city.isEmpty ? "\(dateLine)  ·  \(time)" : "\(dateLine)  ·  \(time)  ·  \(city)"
    }

    /// The same beats and pacing as Android: each step held long enough to read, never longer
    /// than the real work when the work is slower.
    private func build() async {
        guard !revealed, stepLine.isEmpty else { return }
        sun = SunSign.name(month: profile.birthMonth, day: profile.birthDay)

        stepLine = city.isEmpty ? "Setting your birth moment…" : "Finding \(city) on the map…"
        haptic += 1
        let placeKnown = profile.latitude != nil && profile.longitude != nil
        if placeKnown, let lat = profile.latitude, let lon = profile.longitude {
            stepLine = "Found \(city)  ·  \(String(format: "%.2f", lat))°, \(String(format: "%.2f", lon))°"
        }
        try? await Task.sleep(for: .milliseconds(900))

        stage = 1
        stepLine = "Reading the sky at \(time) on \(dateLine)…"
        haptic += 1
        let started = Date()
        let chart = Sky.shared.castNatal(
            year: Int32(profile.birthYear) ?? 2000,
            month: Int32(profile.birthMonth),
            day: Int32(profile.birthDay),
            time24: time,
            zoneId: profile.timeZoneId ?? TimeZone.current.identifier,
            latitude: profile.latitude ?? 0,
            longitude: profile.longitude ?? 0
        )
        let elapsed = Date().timeIntervalSince(started)
        if elapsed < 0.95 { try? await Task.sleep(for: .seconds(0.95 - elapsed)) }

        stage = 2
        haptic += 1
        try? await Task.sleep(for: .milliseconds(600))

        if let chart, !chart.planets.isEmpty {
            let western = Sky.shared.westernView(chart: chart, year: Int32(profile.birthYear) ?? 2000, month: Int32(profile.birthMonth), day: Int32(profile.birthDay))
            let planets = western.planets
            func planet(_ name: String) -> PlanetPosition? { planets.first { $0.name.caseInsensitiveCompare(name) == .orderedSame } }
            wheel = planets
                .filter { $0.name != "Ascendant" }
                .map { WheelBody(name: $0.name, longitude: $0.longitude, isRetrograde: $0.isRetrograde, house: Int($0.house)) }
            ascendant = placeKnown ? planet("Ascendant")?.longitude : nil
            if let s = planet("Sun") { sun = s.rasiName }
            if let m = planet("Moon") { moon = m.rasiName }
            if placeKnown, !western.ascendant.isEmpty { rising = western.ascendant }

            if let s = planet("Sun") {
                stepLine = s.withinSignDegreeLabel.map { "Sun placed at \($0) \(s.rasiName)" } ?? "Sun placed in \(sun)"
            }
            try? await Task.sleep(for: .milliseconds(700))
            if let m = planet("Moon") {
                stepLine = m.withinSignDegreeLabel.map { "Moon placed at \($0) \(m.rasiName)" } ?? "Moon placed in \(m.rasiName)"
            }
        }

        stage = 3
        stepLine = rising != "—"
            ? "Rising sign found: \(rising)"
            : (profile.birthPlace.isEmpty ? "Rising sign needs a birth place, so we'll leave it open" : "Working out your rising sign…")
        haptic += 1
        try? await Task.sleep(for: .milliseconds(800))

        stepLine = Self.readyLine(profile.coreFocus)
        haptic += 1
        try? await Task.sleep(for: .milliseconds(1400))
        revealed = true
    }

    private static func readyLine(_ focus: String) -> String {
        let f = focus.lowercased()
        if f.contains("love") { return "Your chart is ready. Let's look at love first." }
        if f.contains("money") { return "Your chart is ready. Let's look at money first." }
        if f.contains("work") { return "Your chart is ready. Let's look at your work first." }
        if f.contains("life path") { return "Your chart is ready. Let's find your path." }
        if f.contains("mind") { return "Your chart is ready. Let's find you some calm." }
        return "Your chart is ready."
    }
}

/// One of the three lights, lit as it is worked out (Android: LuminaBadge).
private struct LuminaBadge: View {
    enum Kind { case sun, moon, rising }

    let label: String
    let sign: String
    let kind: Kind
    let lit: Bool

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(lit ? Color.cardElevated : Color.cardInset)
                Circle()
                    .strokeBorder(lit ? Color.gold : Color.separator, lineWidth: lit ? 1.2 : 0.6)
                Canvas { context, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let ink = lit ? Color.gold : Color.inkMuted.opacity(0.7)
                    switch kind {
                    case .sun:
                        context.stroke(Path(ellipseIn: CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)), with: .color(ink), lineWidth: 1.4)
                        for i in 0 ..< 8 {
                            let a = Double(i) * .pi / 4
                            var ray = Path()
                            ray.move(to: CGPoint(x: c.x + 8.5 * cos(a), y: c.y + 8.5 * sin(a)))
                            ray.addLine(to: CGPoint(x: c.x + 12 * cos(a), y: c.y + 12 * sin(a)))
                            context.stroke(ray, with: .color(ink), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                        }
                    case .moon:
                        let r: CGFloat = 9
                        var p = Path()
                        p.move(to: CGPoint(x: c.x + r * 0.4, y: c.y - r))
                        p.addCurve(to: CGPoint(x: c.x + r * 0.4, y: c.y + r), control1: CGPoint(x: c.x - r * 1.3, y: c.y - r * 0.7), control2: CGPoint(x: c.x - r * 1.3, y: c.y + r * 0.7))
                        p.addCurve(to: CGPoint(x: c.x + r * 0.4, y: c.y - r), control1: CGPoint(x: c.x - r * 0.3, y: c.y + r * 0.5), control2: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.5))
                        context.fill(p, with: .color(ink))
                    case .rising:
                        let r: CGFloat = 10
                        var horizon = Path()
                        horizon.move(to: CGPoint(x: c.x - r * 0.8, y: c.y + r * 0.35))
                        horizon.addLine(to: CGPoint(x: c.x + r * 0.8, y: c.y + r * 0.35))
                        context.stroke(horizon, with: .color(ink.opacity(0.55)), lineWidth: 1.2)
                        var shaft = Path()
                        shaft.move(to: CGPoint(x: c.x, y: c.y + r * 0.35))
                        shaft.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.8))
                        context.stroke(shaft, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                        var head = Path()
                        head.move(to: CGPoint(x: c.x, y: c.y - r * 0.9))
                        head.addLine(to: CGPoint(x: c.x - 4, y: c.y - r * 0.4))
                        head.addLine(to: CGPoint(x: c.x + 4, y: c.y - r * 0.4))
                        head.closeSubpath()
                        context.fill(head, with: .color(ink))
                    }
                }
                .frame(width: 32, height: 32)
            }
            .frame(width: 56, height: 56)
            .scaleEffect(lit ? 1 : 0.85)
            .opacity(lit ? 1 : 0.25)
            .animation(.spring(response: 0.5, dampingFraction: 0.55), value: lit)

            Text(label.uppercased())
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 11, lineHeight: 14, tracking: 1.6))
                .foregroundStyle(Color.gold.opacity(lit ? 0.9 : 0.45))
            Text(sign)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 17, lineHeight: 22, tracking: 0))
                .foregroundStyle(lit ? Color.ink : Color.inkMuted)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.4), value: sign)
        }
        .frame(maxWidth: .infinity)
    }
}
