import OrbitaraCore
import SwiftUI

/// The first screen (Android: ui/onboarding/WelcomeScreen.kt).
///
/// A star-chart plate rather than an ad: gold corner brackets frame the page like an engraved atlas
/// sheet, the live sky of this minute draws itself in the middle, and a three-beat story says what
/// Orbitara does. The live date and the Moon's real phase sit in the plate's margins, so the first
/// thing on screen is already true and already the reader's.
struct WelcomeView: View {
    let onNext: () -> Void
    let onLogin: () -> Void

    private struct Beat {
        let line: String
        let fact: String
    }

    private static let story = [
        Beat(line: "This is the sky right now.", fact: "Every planet here is where it is tonight, worked out on your phone. Every star is a real one, from the Yale Bright Star Catalogue."),
        Beat(line: "Yours happened once.", fact: "The sky at the minute you were born never repeats. Orbitara draws it from your birth details."),
        Beat(line: "Then we read it for you.", fact: "Your chart, your day and your questions, answered in plain words."),
    ]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    @State private var enter: CGFloat = 0
    @State private var beat = 0
    @State private var beatFill: CGFloat = 0
    @State private var beatTask: Task<Void, Never>?
    @State private var visible = false

    // The live sky, computed once on open.
    private let sky = WelcomeSky.now()

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            // The tilting star field is onboarding's alone; it starts here, on the night page.
            if colorScheme == .dark { GyroStarfield() }
            EngravedSky(plate: .orion, placement: .headerEnd, intensity: 0.35)

            CornerBrackets(progress: enter)
                .padding(12)
                .opacity(enter)

            GeometryReader { geometry in
                if typeSize >= .xxLarge || geometry.size.height < 700 {
                    ScrollView {
                        content(wheelSide: min(max(geometry.size.width - 56, 0), 240))
                    }
                } else {
                    content(wheelSide: nil)
                }
            }
        }
        .onAppear {
            visible = true
            if reduceMotion || voiceOver || switchControl {
                enter = 1
            } else {
                withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.1)) { enter = 1 }
            }
            runStory()
        }
        .onChange(of: reduceMotion) {
            if reduceMotion { enter = 1 }
            runStory()
        }
        .onChange(of: voiceOver) { enter = 1; runStory() }
        .onChange(of: switchControl) { enter = 1; runStory() }
        .onChange(of: scenePhase) { runStory() }
        .onDisappear { visible = false; beatTask?.cancel() }
    }

    private var automaticStory: Bool {
        visible && !reduceMotion && !voiceOver && !switchControl && scenePhase == .active
    }

    private func content(wheelSide: CGFloat?) -> some View {
        VStack(spacing: 0) {
            masthead
            marginNotes
                .padding(.top, 10)
                .opacity(enter)
            Text("Astrology that shows its work.")
                .textStyle(.ritual.size(22, lineHeight: 28))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .opacity(enter)

            if let wheelSide {
                skyWheel(side: wheelSide).padding(.vertical, 20)
            } else {
                GeometryReader { geometry in
                    skyWheel(side: min(geometry.size.width, geometry.size.height, 340))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            storyView
                .padding(.top, 0)

            Group {
                if voiceOver || switchControl || typeSize.isAccessibilitySize {
                    PrimaryPill("Begin", action: onNext)
                } else {
                    SwipeToUnlockSlider(text: "Slide to begin", onUnlock: onNext)
                }
            }
            .frame(maxWidth: 460)
            .padding(.top, 18)

            Text("About a minute · your birth date, time and place")
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .regular, size: 12, lineHeight: 16, tracking: 0.2))
                .foregroundStyle(.inkMuted)
                .multilineTextAlignment(.center)
                .padding(.top, 8)

            Button("I already have an account", action: onLogin)
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .medium, size: 14, lineHeight: 20, tracking: 0))
                .foregroundStyle(.inkSecondary)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
    }

    private func skyWheel(side: CGFloat) -> some View {
        NatalWheel(bodies: sky.bodies, aspects: sky.aspects, accessibilityTitle: "The sky right now")
            .frame(width: side, height: side)
            .scaleEffect(0.94 + 0.06 * enter)
    }

    private var masthead: some View {
        HStack {
            Text("ORBITARA")
                .font(Font(OrbitaraFont.uiFont(.wordmark, .medium, size: 15)))
                .tracking(4)
                .foregroundStyle(.ink)
                .accessibilityLabel("Orbitara")
            Spacer()
            CelestialThemeSwitch(width: 54, height: 28)
        }
    }

    private var marginNotes: some View {
        HStack(alignment: .top) {
            MarginNote(label: "The sky at", value: sky.dateLine, alignEnd: false)
            Spacer()
            if let moon = sky.moonLine {
                MarginNote(label: "Moon", value: moon.uppercased(), alignEnd: true)
            }
        }
    }

    private var storyView: some View {
        Button(action: advance) {
            VStack(spacing: 16) {
                HStack(spacing: 6) {
                    ForEach(Self.story.indices, id: \.self) { i in
                        let fill: CGFloat = i < beat ? 1 : i == beat ? (automaticStory ? beatFill : 1) : 0
                        ZStack(alignment: .leading) {
                            Capsule().fill(.hairline)
                            Capsule().fill(.gold).frame(width: 28 * fill)
                        }
                        .frame(width: 28, height: 2)
                    }
                }
                .accessibilityHidden(true)
                ZStack {
                    VStack(spacing: 10) {
                        Text(Self.story[beat].line)
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: -0.3))
                            .foregroundStyle(.ink)
                        Text(Self.story[beat].fact)
                            .textStyle(OrbitaraTextStyle(face: .sans, weight: .regular, size: 15, lineHeight: 22, tracking: 0))
                            .foregroundStyle(.inkSecondary)
                            .padding(.horizontal, 8)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 118, alignment: .top)
                    .id(beat)
                    .transition(reduceMotion ? .identity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: OrbitaraMotion.revealRise)),
                        removal: .opacity.combined(with: .offset(y: -OrbitaraMotion.revealRise))
                    ))
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 460)
        .contentShape(Rectangle())
        .accessibilityLabel(Self.story[beat].line + " " + Self.story[beat].fact)
        .accessibilityValue("Introduction \(beat + 1) of \(Self.story.count)")
        .accessibilityHint("Shows the next introduction card")
    }

    /// Each beat waits 0.4 s, then its bar fills over 4.2 s and the next one comes up.
    private func runStory() {
        beatTask?.cancel()
        guard automaticStory else { beatFill = 1; return }
        beatTask = Task { @MainActor in
            beatFill = 0
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: 4.2)) { beatFill = 1 }
            try? await Task.sleep(for: .milliseconds(4200))
            guard !Task.isCancelled else { return }
            advance()
        }
    }

    private func advance() {
        withAnimation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion)) { beat = (beat + 1) % Self.story.count }
        runStory()
    }
}

private struct MarginNote: View {
    let label: String
    let value: String
    let alignEnd: Bool

    var body: some View {
        VStack(alignment: alignEnd ? .trailing : .leading, spacing: 0) {
            Text(label.uppercased())
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .medium, size: 9.5, lineHeight: 13, tracking: 1.6))
                .foregroundStyle(.gold)
            Text(value)
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .regular, size: 11, lineHeight: 15, tracking: 0.8))
                .foregroundStyle(.inkSecondary)
        }
    }
}

/// Four gold corner brackets that frame the page like an engraved atlas sheet.
private struct CornerBrackets: View {
    let progress: CGFloat

    var body: some View {
        Canvas { context, size in
            let arm = 26 * progress
            let gold = Color.gold.opacity(0.7)
            func bracket(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat) {
                var p = Path()
                p.move(to: CGPoint(x: x + dx * arm, y: y))
                p.addLine(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y + dy * arm))
                context.stroke(p, with: .color(gold), lineWidth: 1)
                let c = CGPoint(x: x + dx * 5, y: y + dy * 5)
                context.fill(Path(ellipseIn: CGRect(x: c.x - 1.6, y: c.y - 1.6, width: 3.2, height: 3.2)), with: .color(gold))
            }
            bracket(0, 0, 1, 1)
            bracket(size.width, 0, -1, 1)
            bracket(0, size.height, 1, -1)
            bracket(size.width, size.height, -1, -1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The sky of this minute from the shared engine: tropical positions of the seven classical
/// bodies, the date line and the Moon line for the margins.
struct WelcomeSky {
    let bodies: [WheelBody]
    let aspects: [WheelLayout.Aspect]
    let dateLine: String
    let moonLine: String?

    static func now() -> WelcomeSky {
        let engine = PlanetaryTransitEngine.shared
        let jd = engine.julianDay(epochMs: Int64(Date().timeIntervalSince1970 * 1000))
        let longitudes = engine.tropicalLongitudes(jd: jd)
        let bodies = engine.WESTERN_BODIES.compactMap { name -> WheelBody? in
            guard let lon = longitudes[name]?.doubleValue else { return nil }
            return WheelBody(name: name, longitude: lon, isRetrograde: engine.tropicalSpeed(name: name, jd: jd) < 0)
        }
        let elongation = LocalMoon.shared.elongationDeg(jd: jd)
        let lit = Int(((1 - cos(elongation * .pi / 180)) / 2 * 100).rounded())
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM yyyy · HH:mm"
        return WelcomeSky(
            bodies: bodies,
            aspects: WheelAspectBridge.current(bodies),
            dateLine: formatter.string(from: .now).uppercased(),
            moonLine: "\(LocalMoon.shared.phaseNameFor(elongationDeg: elongation)) · \(lit)% lit"
        )
    }
}
