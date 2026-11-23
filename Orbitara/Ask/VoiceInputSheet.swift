import OrbitaraCore
import SwiftUI

struct VoiceInputSheet: View {
    /// The session the sheet opened for, taken when it opens. It used to be passed in, but a
    /// sheet's content can be built with a stale value of its parent's state, which made the
    /// sheet see an empty owner and close itself before anyone could speak.
    @State private var session = ProfileStore.shared.lease
    let onUse: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    @State private var model = VoiceInputModel(driver: DebugLaunch.page == "voice" ? DemoVoiceInput() : AppleVoiceInput())
    #else
    @State private var model = VoiceInputModel(driver: AppleVoiceInput())
    #endif

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Eyebrow(title)
                    Image(systemName: model.isRecording ? "waveform" : "mic")
                        .font(.system(size: 40, weight: .light)).foregroundStyle(.gold)
                        .frame(minHeight: 60).accessibilityHidden(true)
                    Text(words)
                        .textStyle(.ritual.size(26, lineHeight: 32))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 96)
                    if ProfileStore.shared.isCurrent(session), model.transcript.isEmpty, !failed, let example {
                        Text("“\(example)”")
                            .textStyle(.ritual.size(19, lineHeight: 25))
                            .foregroundStyle(.inkMuted)
                            .multilineTextAlignment(.center)
                            .transition(.opacity)
                    }
                    controls
                }
                .padding(24)
            }
            .foregroundStyle(.ink).background(Color.canvas)
            .navigationTitle("Ask with your voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { begin() }
        .onDisappear { model.cancel() }
        .onChange(of: scenePhase) { _, phase in if phase == .background { close() } }
        .onChange(of: ProfileStore.shared.lease) { close() }
    }

    private var title: String {
        switch model.stage {
        case .idle, .requesting: "Opening the microphone"
        case .listening: "Listening"
        case .finishing: "Finishing"
        case .heard: "Heard you"
        case .failed: "Voice"
        }
    }

    /// One question the reader could say, from a free topic, as Android offers it.
    @State private var example: String? = {
        let topics = AskQuestionBank.shared.topics.filter { !$0.isPro }
        guard let topic = topics.randomElement() else { return nil }
        return AskQuestionBank.shared.shuffled(topic: topic, personName: YourPersonStore.shared.current?.firstName, count: 1).first
    }()

    private var failed: Bool { if case .failed = model.stage { true } else { false } }

    private var words: String {
        guard ProfileStore.shared.isCurrent(session) else { return "Your account changed. Open voice input again." }
        if case .failed(let failure) = model.stage { return failure.message }
        return model.transcript.isEmpty ? "Ask anything, out loud." : model.transcript
    }

    @ViewBuilder private var controls: some View {
        switch model.stage {
        case .idle, .requesting:
            ProgressView().tint(.gold).accessibilityLabel("Opening the microphone")
        case .listening:
            PrimaryPill("Done", action: model.finish)
        case .finishing:
            ProgressView().tint(.gold).accessibilityLabel("Finishing transcription")
        case .heard:
            PrimaryPill("Use question") {
                guard ProfileStore.shared.isCurrent(session), let words = model.useQuestion() else { close(); return }
                onUse(words)
                dismiss()
            }
            SecondaryPill(title: "Try again", action: begin)
        case .failed(let failure):
            if failure == .permission {
                Button("Open Settings") {
                    model.cancel()
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .tint(.gold).frame(minHeight: 44)
            } else if failure != .restricted && failure != .unavailable {
                PrimaryPill("Try again", action: begin)
            }
        }
    }

    private func begin() {
        guard ProfileStore.shared.isCurrent(session) else { close(); return }
        model.begin(locale: .current)
    }
    private func close() { model.cancel(); dismiss() }
}

#if DEBUG
/// Store captures only (-orbitaraPage voice): hears a question word by word, no microphone.
@MainActor final class DemoVoiceInput: VoiceInputDriver {
    private var task: Task<Void, Never>?
    func authorize() async -> VoicePermission { .allowed }
    func start(locale: Locale, receive: @escaping @MainActor (VoiceEvent) -> Void) throws {
        let words = "Will I get the job I interviewed for on Friday?".split(separator: " ")
        receive(.partial(words.prefix(4).joined(separator: " ")))
        task = Task {
            for count in 1 ... words.count {
                do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
                receive(.partial(words.prefix(count).joined(separator: " ")))
            }
        }
    }
    func finish() {}
    func cancel() { task?.cancel() }
}
#endif
