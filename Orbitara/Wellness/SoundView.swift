import AVFoundation
import Combine
import SwiftUI

/// Android's seven tones and box-breathing session, with native iPhone playback controls.
struct SoundView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var audio = WellnessAudio()
    @State private var selectedHz = 432
    @State private var timerMinutes = 15
    @State private var elapsed = 0.0
    @State private var lastTick = ProcessInfo.processInfo.systemUptime
    @State private var finished = false
    @State private var sessions = 0
    @State private var paywall = false
    private let needs: [(String, Int)] = [("Sleep", 432), ("Cramp days", 528), ("Stress", 528),
        ("After an argument", 639), ("Focus", 741), ("A worry", 396), ("Overthinking", 852), ("Reset", 963)]
    private let phases = ["Breathe in", "Hold", "Breathe out", "Rest"]
    private var tones: [WellnessCopy.Tone] { WellnessCopy.shared?.tones ?? [] }
    private var tone: WellnessCopy.Tone? { tones.first { $0.hz == selectedHz } }
    private var phaseIndex: Int { Int(elapsed) / 4 % 4 }
    private var phaseText: String { finished ? "Well done." : audio.isPlaying ? phases[phaseIndex] : "Press play, then breathe with the circle" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Eyebrow("Orbitara wellness")
                    Text("Sound").textStyle(.heroHeadline.size(38, lineHeight: 44)).accessibilityAddTraits(.isHeader)
                    Text("A steady tone and a slow breath. Pick what you need right now and give it ten minutes.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    if let tone {
                        needPicker
                        player(tone)
                        timerPicker
                        Eyebrow("The seven tones")
                        ForEach(tones) { item in toneCard(item) }
                        explanation
                    } else {
                        ContentUnavailableView("Sound couldn’t be opened", systemImage: "speaker.slash",
                            description: Text("Close this page and try again."))
                    }
                }
                .foregroundStyle(.ink).frame(maxWidth: 600).frame(maxWidth: .infinity).padding(24)
            }
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("sound"), placement: .headerEnd, intensity: 0.45)
                }.ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel("Close Sound")
                }
            }
            .sheet(isPresented: $paywall) { PaywallView(reason: .general) }
        }
        .preferredColorScheme(.dark).tint(.gold)
        .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in tick() }
        .onChange(of: scenePhase) { _, value in if value != .active { audio.pause() } }
        .onChange(of: paywall) { _, showing in if showing { audio.pause() } }
        .onChange(of: AccountState.shared.isPremium) { _, pro in
            if !pro && locked(selectedHz) { audio.pause(); selectedHz = 432; elapsed = 0 }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in audio.pause() }
        .onDisappear { audio.pause(); audio.stop(); paywall = false }
        .modifier(RemoteFeatureGate(key: "sound", title: "Sound"))
        #if DEBUG
        .task {
            // Store recordings (`-orbitaraLive YES`): press play so the breathing circle moves.
            guard DebugLaunch.live, !audio.isPlaying else { return }
            try? await Task.sleep(for: .seconds(1.5))
            togglePlay()
        }
        #endif
        .sensoryFeedback(.success, trigger: finished)
        .sensoryFeedback(.selection, trigger: selectedHz)
    }

    private var needPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow("What do you need right now?")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(needs, id: \.0) { label, hz in
                        Button { choose(hz) } label: {
                            HStack(spacing: 6) {
                                Text(label)
                                if locked(hz) { Image(systemName: "lock").accessibilityLabel("Pro") }
                            }
                            .textStyle(.todayCaption.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
                            .background(selectedHz == hz ? Color.cardInset : .clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(selectedHz == hz ? Color.gold : Color.hairline))
                        }
                        .accessibilityAddTraits(selectedHz == hz ? .isSelected : [])
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    private func player(_ tone: WellnessCopy.Tone) -> some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().strokeBorder(Color.gold.opacity(0.6), lineWidth: 1)
                    .background(Circle().fill(Color.gold.opacity(0.06)))
                    .scaleEffect(reduceMotion ? 0.86 : audio.isPlaying && phaseIndex < 2 ? 1 : 0.74)
                    .animation(reduceMotion ? nil : .linear(duration: 4), value: phaseIndex)
                    .accessibilityHidden(true)
                Text(phaseText).textStyle(.heroHeadline.size(26, lineHeight: 32))
                    .multilineTextAlignment(.center).padding(32)
            }
            .frame(maxWidth: 300).frame(minHeight: typeSize.isAccessibilitySize ? 360 : 260)
            Text("\(tone.hz) Hz · \(tone.name) · \(timeText)")
                .textStyle(.todayCaption).foregroundStyle(.inkSecondary).multilineTextAlignment(.center)
            if finished {
                Text(sessions == 1 ? "One session done. Notice how your shoulders feel." : "\(sessions) sessions done tonight.")
                    .textStyle(.ritual).multilineTextAlignment(.center)
            }
            PrimaryPill(audio.isPlaying ? "Pause" : finished ? "Play again" : "Play \(tone.hz) Hz") { togglePlay() }
            if let error = audio.error { Text(error).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
        }
        .frame(maxWidth: .infinity)
    }

    private var timerPicker: some View {
        Picker("Session timer", selection: $timerMinutes) {
            ForEach([5, 10, 15, 20, 30, 0], id: \.self) { value in
                Text(value == 0 ? "No timer" : "\(value) min").tag(value)
            }
        }
        .pickerStyle(.menu).frame(minHeight: 44)
        .onChange(of: timerMinutes) { elapsed = 0; finished = false; lastTick = ProcessInfo.processInfo.systemUptime }
    }

    private func toneCard(_ item: WellnessCopy.Tone) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(item.hz) Hz").textStyle(.heroHeadline.size(42, lineHeight: 48)).foregroundStyle(.gold)
            Text(item.evidence).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            Text(item.name).textStyle(.ritual.size(24, lineHeight: 30)).accessibilityAddTraits(.isHeader)
            Text(item.oneLine).textStyle(.todayBody)
            Eyebrow("People use it for")
            ForEach(item.moments, id: \.self) { Text("• \($0)").textStyle(.todayBody) }
            Eyebrow("Try it tonight")
            Text(item.ritual).textStyle(.todayBody)
            DisclosureGroup("The story and evidence") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(item.story)
                    Text(item.evidenceNote)
                }.textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 8)
            }
            SecondaryPill(title: locked(item.hz) ? "Open with Pro" : selectedHz == item.hz ? "Selected" : "Use this tone") { choose(item.hz) }
                .accessibilityHint(locked(item.hz) ? "Opens the Pro plans" : "Selects \(item.hz) Hz")
        }
        .padding(22).background(Color.card, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(selectedHz == item.hz ? Color.gold : Color.hairline))
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow("Why the circle")
            Text("Four seconds in, hold, out, rest.").textStyle(.heroHeadline.size(23, lineHeight: 30))
            Text("This is box breathing, taught by clinicians, athletes and the military to settle the body under stress. Research on slow breathing links it to a lower heart rate and a calmer mood. The tone is there to give your attention somewhere steady to rest.")
                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            Text("Each option is a plain, steady tone for rest and focus. It is not a medical treatment. For pain that is severe or new, please see a doctor.")
                .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
        }
    }

    private var timeText: String {
        let seconds = timerMinutes > 0 ? max(0, timerMinutes * 60 - Int(elapsed)) : Int(elapsed)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60) + (timerMinutes > 0 ? " left" : "")
    }

    private func locked(_ hz: Int) -> Bool { hz != 432 && hz != 528 && !AccountState.shared.isPremium }

    private func choose(_ hz: Int) {
        guard !locked(hz) else { paywall = true; return }
        guard selectedHz != hz else { return }
        let wasPlaying = audio.isPlaying
        audio.stop()
        selectedHz = hz
        elapsed = 0
        finished = false
        lastTick = ProcessInfo.processInfo.systemUptime
        if wasPlaying { _ = audio.play("freq_\(hz)", volume: 0.6) }
    }

    private func togglePlay() {
        guard !locked(selectedHz) else { paywall = true; return }
        if audio.isPlaying { audio.pause() }
        else {
            if finished { elapsed = 0; finished = false }
            lastTick = ProcessInfo.processInfo.systemUptime
            _ = audio.play("freq_\(selectedHz)", volume: 0.6)
        }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastTick = now }
        guard audio.isPlaying, scenePhase == .active else { return }
        elapsed += max(0, now - lastTick)
        if timerMinutes > 0 && elapsed >= Double(timerMinutes * 60) {
            elapsed = Double(timerMinutes * 60)
            audio.pause()
            finished = true
            sessions += 1
        }
    }
}
