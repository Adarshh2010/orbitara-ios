import AVFoundation
import Combine
import SwiftUI

/// Sound Sanctuary (Android: ui/explore/SoundSanctuaryContent.kt and SoundSanctuaryScreen.kt): a
/// quiet player first, the library and explanations second, reachable without stopping the tone.
/// Water on the cover, the tone's name in the serif with its frequency in gold, the timer, play and
/// volume in one row, and a single gold line that follows the box breathing (it is not a simulated
/// audio spectrum). The seven tones sit in one list; the timer, volume, the guide and "Find a tone"
/// open as sheets over the player.
struct SoundView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var audio = WellnessAudio()
    @State private var session = ProfileStore.shared.lease
    @State private var selectedHz = 432
    @State private var timerMinutes = 15
    @State private var volume: Float = 0.6
    @State private var elapsed = 0.0
    @State private var breathElapsed = 0.0
    @State private var lastTick = ProcessInfo.processInfo.systemUptime
    @State private var finished = false
    @State private var paywall = false
    @State private var panel: Panel?
    /// Which tone the guide is about: the playing one, or the one whose ⓘ was tapped.
    @State private var guideHz: Int?

    private enum Panel: String, Identifiable {
        case timer, volume, guide, needs
        var id: String { rawValue }
        var title: String {
            switch self {
            case .timer: "Sleep timer"
            case .volume: "Listening volume"
            case .guide: "Your listening guide"
            case .needs: "What do you need?"
            }
        }
    }

    /// Short names, as on Android's player.
    private static let titles = [432: "Rest", 528: "Unwind", 639: "Connection", 741: "Focus", 396: "Let go", 852: "Stillness", 963: "Reset"]
    /// Need-first entry points. Tapping one picks the tone people most often use for it.
    private static let needs: [(String, Int)] = [("Sleep", 432), ("Cramp days", 528), ("Stress", 528),
        ("After an argument", 639), ("Focus", 741), ("A worry", 396), ("Overthinking", 852), ("Reset", 963)]
    private static let timers = [5, 10, 15, 20, 30, 0]
    private static let phases = ["Breathe in", "Hold", "Breathe out", "Rest"]

    private var tones: [WellnessCopy.Tone] { WellnessCopy.shared?.tones ?? [] }
    private var tone: WellnessCopy.Tone? { tones.first { $0.hz == selectedHz } }
    private var phaseIndex: Int { Int(breathElapsed) / 4 }
    private func title(_ hz: Int) -> String { Self.titles[hz] ?? "\(hz) Hz" }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if let tone {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        cover.padding(.top, 12)
                        heading(tone).padding(.top, 20)
                        controls.padding(.top, 12)
                        status.padding(.top, 10)
                        BreathingTrace(elapsed: breathElapsed, playing: audio.isPlaying, reduceMotion: reduceMotion)
                            .frame(height: 32)
                        toneList.padding(.top, 18)
                        guideRow.padding(.top, 20)
                    }
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            } else {
                ContentUnavailableView("Sound couldn’t be opened", systemImage: "speaker.slash",
                    description: Text("Close this page and try again."))
            }
        }
        .foregroundStyle(.ink)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .sheet(item: $panel) { sheet($0) }
        .sheet(isPresented: $paywall) { PaywallView(reason: .general) }
        .task(id: audio.isPlaying) {
            while audio.isPlaying, !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                tick()
            }
        }
        .onChange(of: scenePhase) { _, value in if value != .active { audio.pause() } }
        .onChange(of: paywall) { _, showing in if showing { audio.pause() } }
        .onChange(of: volume) { _, value in audio.setVolume(value) }
        .onChange(of: AccountPresentation.shared.isPremium) { _, pro in
            if !pro && locked(selectedHz) {
                audio.stop()
                selectedHz = 432
                resetSession()
            }
        }
        .onChange(of: ProfileStore.shared.lease) { audio.stop(); dismiss() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in audio.pause() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { notification in
            if notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ==
                AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { audio.pause() }
        }
        .onDisappear { audio.stop(); paywall = false }
        .modifier(WellnessKeepAwake(active: audio.isPlaying && scenePhase == .active))
        .modifier(RemoteFeatureGate(key: "sound", title: "Sound"))
        #if DEBUG
        .task {
            // Store recordings (`-orbitaraLive YES`): press play so the breathing line moves.
            guard DebugLaunch.live, !audio.isPlaying else { return }
            try? await Task.sleep(for: .seconds(1.5))
            togglePlay()
        }
        #endif
        .sensoryFeedback(.success, trigger: finished)
        .sensoryFeedback(.selection, trigger: selectedHz)
        // A soft tap as each breathing phase turns, so the rhythm can be felt with eyes closed.
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: audio.isPlaying ? phaseIndex : -1)
    }

    // MARK: The player

    private var topBar: some View {
        HStack(spacing: 4) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 19, weight: .medium)).frame(width: 44, height: 44)
            }
            .foregroundStyle(.ink)
            .accessibilityLabel("Back")
            Text("Sound Sanctuary")
                .font(OrbitaraFont.sans(17, .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { guideHz = nil; panel = .guide } label: {
                Image(systemName: "info.circle").font(.system(size: 19)).frame(width: 44, height: 44)
            }
            .foregroundStyle(.inkSecondary)
            .accessibilityLabel("Listening guide")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
    }

    private var cover: some View {
        Group {
            if let image = UIImage(named: "sanctuary_water.jpg") {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.cardInset
            }
        }
        .frame(height: typeSize.isAccessibilitySize ? 112 : 168)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityHidden(true)
    }

    private func heading(_ tone: WellnessCopy.Tone) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title(tone.hz)).font(OrbitaraFont.serif(34))
                    Spacer(minLength: 12)
                    hzLabel(tone.hz)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(title(tone.hz)).font(OrbitaraFont.serif(30))
                    hzLabel(tone.hz)
                }
            }
            Text(tone.oneLine)
                .font(OrbitaraFont.sans(14))
                .lineSpacing(4)
                .foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .id(tone.hz)
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.32), value: tone.hz)
    }

    private func hzLabel(_ hz: Int) -> some View {
        Text("\(hz) Hz").font(.system(size: 14, design: .monospaced)).foregroundStyle(.gold)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            sideControl(symbol: "clock", label: timerMinutes == 0 ? "No timer" : "\(timerMinutes) min") { panel = .timer }
                .accessibilityLabel("Sleep timer, \(timerMinutes == 0 ? "no timer" : "\(timerMinutes) minutes")")
            Button { togglePlay() } label: {
                Image(systemName: locked(selectedHz) ? "lock.fill" : audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.canvas)
                    .offset(x: audio.isPlaying || locked(selectedHz) ? 0 : 2)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Color.ink))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(locked(selectedHz) ? "Open this tone with Pro" : audio.isPlaying ? "Pause sound"
                : finished ? "Start again" : elapsed > 0 ? "Resume sound" : "Play sound")
            sideControl(symbol: volume == 0 ? "speaker.slash" : "speaker.wave.2", label: "Volume") { panel = .volume }
        }
    }

    private func sideControl(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(.inkSecondary)
                Text(label).font(OrbitaraFont.sans(13)).foregroundStyle(.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var status: some View {
        let text = audio.error ?? (finished ? "Session complete" : audio.isPlaying ? Self.phases[phaseIndex] : elapsed > 0 ? "Paused" : "Ready to listen")
        let seconds = timerMinutes > 0 ? max(0, timerMinutes * 60 - Int(elapsed)) : Int(elapsed)
        let clock = String(format: "%d:%02d", seconds / 60, seconds % 60) + (timerMinutes > 0 ? " remaining" : "")
        return HStack {
            Text(text).font(OrbitaraFont.sans(12)).foregroundStyle(.inkSecondary)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.3), value: text)
                .accessibilityAddTraits(.updatesFrequently)
            Spacer()
            Text(clock).font(.system(size: 11, design: .monospaced)).foregroundStyle(.inkSecondary).monospacedDigit()
        }
        .frame(minHeight: 30)
    }

    // MARK: The library

    private var toneList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Choose a tone").font(OrbitaraFont.sans(19, .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Find a tone") { panel = .needs }
                    .font(OrbitaraFont.sans(13))
                    .foregroundStyle(.gold)
                    .frame(minHeight: 48)
            }
            VStack(spacing: 0) {
                ForEach(Array(tones.enumerated()), id: \.element.hz) { index, item in
                    toneRow(item)
                    if index < tones.count - 1 {
                        Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.leading, 74)
                    }
                }
            }
            .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private func toneRow(_ item: WellnessCopy.Tone) -> some View {
        let active = item.hz == selectedHz
        let pro = locked(item.hz)
        return HStack(spacing: 0) {
            Button { choose(item.hz) } label: {
                HStack(spacing: 0) {
                    Text("\(item.hz)")
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(active ? Color.gold : Color.inkSecondary)
                        .frame(minWidth: 48, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(title(item.hz)).font(OrbitaraFont.sans(16, .medium)).foregroundStyle(.ink)
                            // Pro sits with the name, the same on every locked row.
                            if pro {
                                Text("PRO")
                                    .font(OrbitaraFont.sans(9, .semibold)).tracking(0.8)
                                    .foregroundStyle(.gold)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.gold.opacity(0.5), lineWidth: 0.8))
                            }
                        }
                        Text(item.moments.first ?? "").font(OrbitaraFont.sans(12)).foregroundStyle(.inkSecondary)
                    }
                    .padding(.horizontal, 10)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title(item.hz)), \(item.hz) hertz, \(item.moments.first ?? "")")
            .accessibilityValue(pro ? "Requires Pro" : "")
            .accessibilityAddTraits(active ? [.isSelected] : [])
            // One trailing slot, the same width on every row: the tick on the tone that is on,
            // an ⓘ for the guide on every other one.
            Group {
                if active {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.gold)
                        .accessibilityHidden(true)
                } else {
                    Button { guideHz = item.hz; panel = .guide } label: {
                        Image(systemName: "info.circle").font(.system(size: 17)).foregroundStyle(.inkSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("About \(item.hz) Hz")
                }
            }
            .frame(width: 44, height: 44)
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .background(active ? Color.gold.opacity(0.06) : Color.clear)
    }

    private var guideRow: some View {
        Button { guideHz = nil; panel = .guide } label: {
            HStack(spacing: 12) {
                Image(systemName: "headphones").font(.system(size: 17)).foregroundStyle(.inkSecondary)
                Text("About your listening session").font(OrbitaraFont.sans(14)).foregroundStyle(.inkSecondary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium)).foregroundStyle(.inkSecondary)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Sheets

    private func sheet(_ shown: Panel) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch shown {
                    case .timer:
                        note("The tone stops when your time is up.")
                        ForEach(Self.timers, id: \.self) { minutes in
                            choice(minutes == 0 ? "No timer" : "\(minutes) minutes", selected: minutes == timerMinutes) {
                                timerMinutes = minutes
                                elapsed = 0; finished = false; lastTick = ProcessInfo.processInfo.systemUptime
                                panel = nil
                            }
                        }
                    case .volume:
                        note("Start low and find a comfortable level.")
                        HStack(spacing: 14) {
                            Image(systemName: "speaker").foregroundStyle(.inkSecondary)
                            Slider(value: $volume, in: 0 ... 1).tint(.ink).accessibilityLabel("Sound volume")
                            Image(systemName: "speaker.wave.3").foregroundStyle(.inkSecondary)
                        }
                        .padding(.top, 20)
                    case .needs:
                        ForEach(Self.needs, id: \.0) { need, hz in
                            Button { choose(hz); panel = nil } label: {
                                HStack {
                                    Text(need).font(OrbitaraFont.sans(16)).foregroundStyle(.ink)
                                    Spacer()
                                    Text(locked(hz) ? "\(hz) Hz · Pro" : "\(hz) Hz").font(OrbitaraFont.sans(12)).foregroundStyle(.inkSecondary)
                                }
                                .frame(minHeight: 56)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Rectangle().fill(Color.hairline).frame(height: 0.5)
                        }
                    case .guide:
                        if let item = tones.first(where: { $0.hz == (guideHz ?? selectedHz) }) {
                            section("\(item.hz) Hz · \(item.name)", item.ritual)
                            section("Good moments for this tone", item.moments.joined(separator: "\n"))
                            section("The breathing rhythm", "Four seconds in, hold, out, rest. Follow the line while you listen, or simply breathe at your own pace.")
                            section("Where it comes from", item.story)
                            section(item.evidence, item.evidenceNote)
                            Text("Cover: NASA Earth Observatory / ocean surface, Red Sea.")
                                .font(OrbitaraFont.sans(10)).foregroundStyle(.inkSecondary)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
            .background(Color.card.ignoresSafeArea())
            .navigationTitle(shown.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { panel = nil }.foregroundStyle(.gold) }
            }
        }
        .presentationDetents(shown == .guide || shown == .needs ? [.medium, .large] : [.medium])
        .presentationCornerRadius(28)
        .presentationBackground(Color.card)
        .tint(.gold)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(OrbitaraFont.sans(14)).lineSpacing(5).foregroundStyle(.inkSecondary).padding(.bottom, 14)
    }

    private func choice(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label).font(OrbitaraFont.sans(16)).foregroundStyle(.ink)
                Spacer()
                if selected { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.gold) }
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(OrbitaraFont.sans(16, .semibold)).foregroundStyle(.ink)
            Text(body).font(OrbitaraFont.sans(14)).lineSpacing(7).foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 24)
    }

    // MARK: Playback

    private func locked(_ hz: Int) -> Bool { hz != 432 && hz != 528 && !AccountPresentation.shared.isPremium }

    private func choose(_ hz: Int) {
        guard ProfileStore.shared.isCurrent(session), scenePhase == .active else { return }
        guard !locked(hz) else { paywall = true; return }
        guard selectedHz != hz else { return }
        tick()
        let wasPlaying = audio.isPlaying
        audio.stop()
        selectedHz = hz
        resetSession()
        lastTick = ProcessInfo.processInfo.systemUptime
        if wasPlaying { _ = audio.play("freq_\(hz)", volume: volume) }
    }

    private func togglePlay() {
        guard ProfileStore.shared.isCurrent(session), scenePhase == .active else { return }
        guard !locked(selectedHz) else { paywall = true; return }
        if audio.isPlaying { tick(); audio.pause() }
        else {
            if finished { resetSession() }
            lastTick = ProcessInfo.processInfo.systemUptime
            _ = audio.play("freq_\(selectedHz)", volume: volume)
        }
    }

    private func resetSession() {
        elapsed = 0
        breathElapsed = 0
        finished = false
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastTick = now }
        guard audio.isPlaying, scenePhase == .active else { return }
        let delta = max(0, now - lastTick)
        let played = timerMinutes == 0 ? delta : min(delta, max(0, Double(timerMinutes * 60) - elapsed))
        elapsed += played
        breathElapsed = (breathElapsed + played).truncatingRemainder(dividingBy: 16)
        if timerMinutes > 0 && elapsed >= Double(timerMinutes * 60) {
            elapsed = Double(timerMinutes * 60)
            audio.pause()
            finished = true
        }
    }
}

/// One gold line that swells with the breath: in, hold full, out, rest low. Flat and faint while
/// the tone is paused.
private struct BreathingTrace: View {
    let elapsed: Double
    let playing: Bool
    let reduceMotion: Bool

    /// 0 at rest, 1 at the top of the breath.
    private var breath: CGFloat {
        guard playing, !reduceMotion else { return playing ? 0.5 : 0 }
        let t = elapsed.truncatingRemainder(dividingBy: 16)
        let eased = { (x: Double) in CGFloat(0.5 - 0.5 * cos(.pi * x)) }
        switch t {
        case ..<4: return eased(t / 4)
        case ..<8: return 1
        case ..<12: return 1 - eased((t - 8) / 4)
        default: return 0
        }
    }

    var body: some View {
        Canvas { ctx, size in
            let amplitude = playing ? 3 + 8 * breath : 2
            var path = Path()
            for i in 0 ... 100 {
                let t = CGFloat(i) / 100
                let point = CGPoint(x: size.width * t, y: size.height / 2 + sin(t * 2 * .pi) * amplitude * sin(t * .pi))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            ctx.stroke(path, with: .color(Color.gold.opacity(playing ? 0.65 : 0.22)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}
