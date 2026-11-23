import AVFoundation
import Combine
import SwiftUI

/// Orba (Android: ui/void_/VoidScreen.kt and VoidExperience.kt): a full-screen, 60-second reset,
/// always at night. The reader writes one thought; for a minute the disc and the words inside it
/// shrink together while short breathing lines change, until the disc becomes one point of warm
/// light that brightens once and goes out.
///
/// The thought is never persisted or sent by this view. It leaves only if the reader taps
/// "Talk it through", which hands it to Ask.
struct OrbaView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model = OrbaSessionBridge.make()
    @State private var muted = false
    @State private var audio = WellnessAudio()
    @FocusState private var writing: Bool
    let onTalk: (String) -> Void

    private var phase: OrbaSession.Phase { model.phase }
    private var thought: String {
        get { model.thought }
        nonmutating set { model.thought = newValue }
    }
    private var elapsed: Double { model.elapsed }
    private var progress: Double { model.progress }
    private var line: String {
        WellnessCopy.shared?.timeline.first(where: { progress >= $0.start && progress < $0.end })?.text
            ?? "You are here. That is enough."
    }
    private var placeholder: String {
        let first = ProfileStore.shared.profile?.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "Write what is bothering you" : "Write what is bothering you, \(first)"
    }

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            Group {
                // The loop's first frame sits underneath, so the Milky Way is there the moment
                // Orba opens (the video takes a moment to start) and stays, still, with Reduce Motion.
                if let still = UIImage(named: "wellness_sky_still.jpg") {
                    Image(uiImage: still).resizable().scaledToFill()
                }
                if !reduceMotion {
                    LoopingVideo(name: "wellness_sky_loop")
                }
            }
            .opacity(0.65)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            EngravedSky(plate: SkyRotation.forSlot("orba"), placement: .low, intensity: 0.45)
                .ignoresSafeArea()

            Group {
                switch phase {
                case .input: input
                case .breathing: experience
                case .complete: completion
                case .closed: Color.clear
                }
            }
            .transition(.opacity)

            if !reduceMotion {
                VStack {
                    Spacer()
                    // The video's licence (CC BY 4.0) asks for this line.
                    Text("Sky: ESO/B. Tafreshi (CC BY 4.0)")
                        .font(OrbitaraFont.sans(10))
                        .foregroundStyle(Color.inkMuted.opacity(0.5))
                        .padding(.bottom, 2)
                }
                .ignoresSafeArea(.keyboard)
                .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.7), value: phase)
        .preferredColorScheme(.dark)
        .tint(.gold)
        .onAppear { model.setForeground(scenePhase == .active) }
        .task(id: phase) {
            while phase == .breathing, !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                model.tick(at: ProcessInfo.processInfo.systemUptime)
            }
        }
        .onChange(of: phase) { if phase == .complete { audio.stop() } }
        .onChange(of: scenePhase) { _, value in
            model.setForeground(value == .active)
            if value != .active { audio.pause() }
            else { resumeAudio() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
                AVAudioSession.InterruptionType.began.rawValue { silenceAudio() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { notification in
            if notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ==
                AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { silenceAudio() }
        }
        .onChange(of: ProfileStore.shared.lease) { model.close(); audio.stop() }
        .onDisappear { model.close(); audio.stop() }
        .modifier(WellnessKeepAwake(active: phase == .breathing && scenePhase == .active))
        .modifier(RemoteFeatureGate(key: "orba", title: "Orba"))
        .sensoryFeedback(.success, trigger: phase == .complete)
        #if DEBUG
        .task {
            // Store recordings (`-orbitaraLive YES`): a thought is written, then let go.
            guard DebugLaunch.live, thought.isEmpty else { return }
            try? await Task.sleep(for: .seconds(1.2))
            // `-orbitaraOrbaThought "…"` writes a different thought, for reels.
            for ch in UserDefaults.standard.string(forKey: "orbitaraOrbaThought") ?? "I keep replaying what I said in the meeting." {
                thought.append(ch)
                try? await Task.sleep(for: .milliseconds(55))
            }
            try? await Task.sleep(for: .seconds(0.9))
            begin()
        }
        #endif
    }

    private func closeButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 17, weight: .regular)).foregroundStyle(.inkMuted)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }

    private var input: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    HStack { closeButton("Close Orba") { dismiss() }; Spacer() }
                        .padding(.horizontal, 8)
                    VStack(spacing: 10) {
                        Text("Set down one thought")
                            .font(OrbitaraFont.serif(writing ? 24 : 32))
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        if !writing {
                            Text("Write what is on your mind. For the next minute, just breathe and watch it drift away.")
                                .textStyle(.todayBody.size(15, lineHeight: 22))
                                .foregroundStyle(.inkSecondary)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .padding(.top, writing ? 4 : 20)
                    Spacer(minLength: 12)
                    OrbaDisc(text: "", progress: 0, firm: !thought.trimmingCharacters(in: .whitespaces).isEmpty, breathe: !reduceMotion)
                        .frame(width: 280, height: 280)
                        .scaleEffect(writing ? 0.65 : 1)
                    Spacer(minLength: 12)
                    VStack(spacing: 16) {
                        TextField("", text: Binding(get: { model.thought }, set: { model.thought = $0 }), prompt: Text(placeholder).foregroundStyle(Color.inkMuted))
                            .textStyle(.todayBody)
                            .foregroundStyle(.ink)
                            .focused($writing)
                            .submitLabel(.done)
                            .onSubmit { begin() }
                            .privacySensitive()
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.lineSeparator, lineWidth: 0.8))
                            .accessibilityLabel("The thought you want to set down")
                        if !thought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            PrimaryPill("Begin") { begin() }
                                .frame(minWidth: 160)
                                .transition(.opacity)
                        }
                        if !writing {
                            Text("Inspired by pixelthoughts.co")
                                .font(OrbitaraFont.custom(.sans, size: 11, italic: true))
                                .foregroundStyle(.inkMuted)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, writing ? 8 : 24)
                    .animation(.easeOut(duration: 0.3), value: thought.isEmpty)
                }
                .frame(minHeight: geometry.size.height)
                .animation(.spring(response: 0.4, dampingFraction: 1), value: writing)
                .onAppear {
                    Task { try? await Task.sleep(for: .seconds(0.5)); if DebugLaunch.live == false { writing = true } }
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollDisabled(!writing && !dynamicTypeSize.isAccessibilitySize)
        }
    }

    private var experience: some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { geo in
                OrbaDisc(text: thought, progress: progress, firm: true, breathe: !reduceMotion)
                    .frame(width: geo.size.width, height: geo.size.height)
                Text(line)
                    .font(OrbitaraFont.serif(26))
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.center)
                    .frame(width: geo.size.width - 64)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2 + 150)
                    .id(line)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.9), value: line)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            HStack {
                closeButton("End early") { dismiss() }
                Spacer()
                Button {
                    muted.toggle()
                    if muted { audio.pause() } else { resumeAudio() }
                } label: {
                    Image(systemName: muted ? "speaker.slash" : "speaker.wave.2").font(.system(size: 17))
                        .foregroundStyle(.inkMuted).frame(width: 44, height: 44)
                }
                .opacity(0.7)
                .accessibilityLabel(muted ? "Unmute" : "Mute")
            }
            .padding(.horizontal, 8)
        }
    }

    private var completion: some View {
        VStack(spacing: 0) {
            Text("That was your minute.")
                .font(OrbitaraFont.serif(32))
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Take one more slow breath before you go.")
                .textStyle(.todayBody.size(15, lineHeight: 22))
                .foregroundStyle(.inkSecondary)
                .padding(.top, 12)
            VStack(spacing: 12) {
                PrimaryPill("Done") { dismiss() }
                    .frame(maxWidth: .infinity)
                SecondaryPill(title: "Talk it through") {
                    guard let prompt = model.takePrompt() else { return }
                    audio.stop(); dismiss(); onTalk(prompt)
                }
            }
            .frame(maxWidth: 280)
            .padding(.top, 48)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func begin() {
        guard model.begin(at: ProcessInfo.processInfo.systemUptime) else { return }
        writing = false
        resumeAudio()
    }

    private func resumeAudio() {
        guard phase == .breathing, scenePhase == .active, !muted, !audio.isPlaying else { return }
        if !audio.play("orba_piano", volume: 0.35) { muted = true }
    }

    private func silenceAudio() {
        guard phase == .breathing else { return }
        audio.pause()
        muted = true
    }
}

/// The disc (Android: OrbaDisc and VoidExperience): a plain filled disc with a gold ring and one
/// quiet outer ring, the thought inside it. Over the minute both shrink together and rise a little,
/// slowly at first so the words stay readable, then the disc gives way to a point of warm light.
private struct OrbaDisc: View {
    let text: String
    let progress: Double
    var firm = true
    var breathe = true

    @State private var breathIn = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let shrink = Self.smoothStep(0.04, 0.88, progress)
            let scale = 1 - (1 - 0.03) * shrink
            let cy = progress > 0 ? h * 0.42 : h / 2
            let center = CGPoint(x: w / 2, y: cy - cy * 0.5 * shrink)
            let discAlpha = 1 - Self.smoothStep(0.84, 0.92, progress)
            let textAlpha = 1 - Self.smoothStep(0.70, 0.84, progress)
            let starIn = Self.smoothStep(0.84, 0.93, progress)
            let starAlpha = starIn * (1 - Self.smoothStep(0.95, 1, progress))
            let ring = firm ? 1.0 : 0.45
            ZStack {
                if discAlpha > 0.01 {
                    ZStack {
                        Circle().strokeBorder(Color.gold.opacity(0.18 * ring * (1 - shrink)), lineWidth: 0.8)
                            .frame(width: 208 * 1.35, height: 208 * 1.35)
                        Circle().fill(Color.cardElevated)
                            .overlay(Circle().strokeBorder(Color.gold.opacity(0.6 * ring), lineWidth: 1))
                            .frame(width: 208, height: 208)
                        if !text.isEmpty {
                            Text(text.trimmingCharacters(in: .whitespacesAndNewlines))
                                .privacySensitive()
                                .font(OrbitaraFont.sans(16, .medium))
                                .lineSpacing(3)
                                .foregroundStyle(.ink)
                                .multilineTextAlignment(.center)
                                .lineLimit(4)
                                .frame(width: 208 * 0.7)
                                .opacity(textAlpha)
                        }
                    }
                    .scaleEffect(scale * (breathe ? (breathIn ? 1.015 : 0.985) : 1))
                    .opacity(discAlpha)
                }
                if starAlpha > 0.01 {
                    let glow = 3 + 9 * starIn
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 1, green: 0.96, blue: 0.85).opacity(0.55 * starAlpha), .clear],
                                             center: .center, startRadius: 0, endRadius: glow * 2.6))
                        .frame(width: glow * 5.2, height: glow * 5.2)
                    Circle().fill(Color(red: 1, green: 0.96, blue: 0.85).opacity(starAlpha)).frame(width: 4.4, height: 4.4)
                }
            }
            .position(center)
        }
        .onAppear {
            guard breathe else { return }
            withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { breathIn = true }
        }
        .accessibilityHidden(true)
    }

    private static func smoothStep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = min(max((x - e0) / (e1 - e0), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// A muted video that loops forever behind the page (Android: CosmicVideoLoopPlayer).
private struct LoopingVideo: UIViewRepresentable {
    let name: String

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp4") else { return view }
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        view.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        player.play()
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: ()) {
        uiView.playerLayer.player?.pause()
        uiView.looper = nil
    }

    final class PlayerView: UIView {
        var looper: AVPlayerLooper?
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
