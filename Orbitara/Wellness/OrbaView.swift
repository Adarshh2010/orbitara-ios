import AVFoundation
import Combine
import SwiftUI

/// A private, foreground-only minute. The thought is never persisted or sent by this view.
struct OrbaView: View {
    private enum Phase { case input, breathing, complete }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = Phase.input
    @State private var thought = ""
    @State private var elapsed = 0.0
    @State private var lastTick = ProcessInfo.processInfo.systemUptime
    @State private var paused = false
    @State private var muted = false
    @State private var audio = WellnessAudio()
    @FocusState private var writing: Bool
    let onTalk: (String) -> Void

    private var progress: Double { min(1, elapsed / 60) }
    private var line: String {
        WellnessCopy.shared?.timeline.first(where: { progress >= $0.start && progress < $0.end })?.text
            ?? "You are here. That is enough."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if phase == .input { input }
                    else if phase == .breathing { experience }
                    else { completion }
                    if let error = audio.error {
                        Text(error).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("orba"), placement: .footerEnd, intensity: 0.4)
                }.ignoresSafeArea()
            }
            .navigationTitle("Orba")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel("Close Orba")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        muted.toggle()
                        if muted { audio.pause() }
                        else if phase == .breathing && !paused { _ = audio.play("orba_piano", volume: 0.35) }
                    } label: {
                        Image(systemName: muted ? "speaker.slash" : "speaker.wave.2").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(muted ? "Unmute piano" : "Mute piano")
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.gold)
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in tick() }
        .onChange(of: scenePhase) { _, value in
            if value != .active && phase == .breathing { pause() }
            lastTick = ProcessInfo.processInfo.systemUptime
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
            if phase == .breathing { pause() }
        }
        .onDisappear { audio.pause(); audio.stop(); thought = "" }
        .modifier(RemoteFeatureGate(key: "orba", title: "Orba"))
        .sensoryFeedback(.success, trigger: phase == .complete)
    }

    private var input: some View {
        VStack(spacing: 20) {
            Eyebrow("Orbitara wellness")
            Text("Set down one thought").textStyle(.heroHeadline.size(34, lineHeight: 40))
                .accessibilityAddTraits(.isHeader)
            Text("Write what is on your mind. For the next minute, just breathe and watch it drift away.")
                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            disc(progress: 0).frame(height: writing ? 150 : 260)
            TextField("Write what is bothering you", text: $thought, axis: .vertical)
                .lineLimit(2 ... 5).textStyle(.todayBody).focused($writing)
                .padding(18).background(Color.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.hairline))
                .accessibilityLabel("The thought you want to set down")
                .privacySensitive()
                .onChange(of: thought) { _, value in if value.count > 400 { thought = String(value.prefix(400)) } }
            PrimaryPill("Begin") { begin() }
                .disabled(thought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text("Inspired by pixelthoughts.co").textStyle(.todayCaption).foregroundStyle(.inkMuted)
        }
        .multilineTextAlignment(.center).foregroundStyle(.ink)
    }

    private var experience: some View {
        VStack(spacing: 28) {
            disc(progress: progress).frame(height: 290)
            Text(line).textStyle(.heroHeadline.size(26, lineHeight: 34))
                .multilineTextAlignment(.center).foregroundStyle(.ink)
                .frame(minHeight: 80).accessibilityAddTraits(.updatesFrequently)
            ProgressView(value: progress).tint(.gold)
                .accessibilityLabel("Your minute").accessibilityValue("\(Int(elapsed)) of 60 seconds")
            SecondaryPill(title: paused ? "Resume" : "Pause") {
                if paused {
                    lastTick = ProcessInfo.processInfo.systemUptime
                    paused = false
                    if !muted { _ = audio.play("orba_piano", volume: 0.35) }
                } else { pause() }
            }
            if paused { Text("Your minute is paused.").textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
        }
    }

    private var completion: some View {
        VStack(spacing: 24) {
            Image(systemName: "sparkle").font(.system(size: 52, weight: .ultraLight)).foregroundStyle(.gold)
                .padding(.top, 70).accessibilityHidden(true)
            Text("That was your minute.").textStyle(.heroHeadline.size(34, lineHeight: 40))
                .accessibilityAddTraits(.isHeader)
            Text("Take one more slow breath before you go.").textStyle(.todayBody).foregroundStyle(.inkSecondary)
            PrimaryPill("Done") { dismiss() }
            SecondaryPill(title: "Talk it through") {
                let clean = thought.trimmingCharacters(in: .whitespacesAndNewlines)
                let prompt = "Something has been on my mind:\n\n\(clean)\n\nHelp me think this through calmly. Keep it kind and plain. If my chart is relevant, use it briefly; if not, leave astrology out."
                thought = ""
                dismiss()
                onTalk(prompt)
            }
        }
        .multilineTextAlignment(.center).foregroundStyle(.ink)
    }

    private func disc(progress: Double) -> some View {
        let eased = 1 - pow(1 - progress, 3)
        let scale = reduceMotion ? 1 : 1 - 0.96 * eased
        return ZStack {
            Circle().strokeBorder(Color.gold.opacity(0.18), lineWidth: 0.8).frame(width: 260, height: 260)
            Circle().fill(Color.card).overlay(Circle().strokeBorder(Color.gold.opacity(0.6), lineWidth: 1))
                .frame(width: 208, height: 208)
            Text(thought).privacySensitive().textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                .multilineTextAlignment(.center).lineLimit(4).frame(width: 150)
                .opacity(phase == .input ? 1 : max(0, 1 - progress / 0.48))
        }
        .scaleEffect(scale)
        .opacity(reduceMotion ? 1 : min(1, (1 - progress) / 0.15))
        .offset(y: reduceMotion ? 0 : -80 * eased)
        .accessibilityHidden(true)
    }

    private func begin() {
        guard !thought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        writing = false
        elapsed = 0
        lastTick = ProcessInfo.processInfo.systemUptime
        paused = false
        phase = .breathing
        if !muted { _ = audio.play("orba_piano", volume: 0.35) }
    }

    private func pause() { paused = true; audio.pause() }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastTick = now }
        guard phase == .breathing, !paused, scenePhase == .active else { return }
        elapsed = min(60, elapsed + min(0.25, max(0, now - lastTick)))
        if elapsed >= 60 { phase = .complete; audio.pause(); audio.stop() }
    }
}
