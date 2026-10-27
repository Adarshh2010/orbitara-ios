import Foundation

@MainActor final class FakeVoice: VoiceInputDriver {
    var permission: VoicePermission = .allowed
    var waitsForPermission = false
    var permissionRequests: [CheckedContinuation<VoicePermission, Never>] = []
    var receivers: [@MainActor (VoiceEvent) -> Void] = []
    var startError: VoiceFailure?
    var starts = 0
    var finishes = 0
    var cancels = 0
    var locale: Locale?
    var onFinish: (() -> Void)?
    var onCancel: (() -> Void)?

    func authorize() async -> VoicePermission {
        if waitsForPermission {
            return await withCheckedContinuation { permissionRequests.append($0) }
        }
        return permission
    }
    func start(locale: Locale, receive: @escaping @MainActor (VoiceEvent) -> Void) throws {
        starts += 1
        self.locale = locale
        if let startError { throw startError }
        receivers.append(receive)
    }
    func finish() { finishes += 1; onFinish?() }
    func cancel() { cancels += 1; onCancel?() }
}

@main enum VoiceInputChecks {
    @MainActor static func wait(_ check: () -> Bool) async {
        for _ in 0..<200 {
            if check() { return }
            try? await Task.sleep(for: .milliseconds(2))
        }
        preconditionFailure("Timed out waiting for voice lifecycle")
    }

    @MainActor static func main() async {
        let voice = FakeVoice()
        let model = VoiceInputModel(driver: voice, limit: .seconds(20), settle: .milliseconds(15))
        model.begin(locale: Locale(identifier: "hi-IN"))
        await wait { model.stage == .listening }
        precondition(voice.starts == 1 && voice.locale?.identifier == "hi-IN")
        precondition(model.useQuestion() == nil, "Listening words must first be reviewed")
        voice.receivers[0](.partial("  What should I focus on?  "))
        precondition(model.transcript == "What should I focus on?")
        model.finish(); model.finish()
        precondition(voice.finishes == 1 && model.stage == .finishing)
        voice.receivers[0](.final("What should I focus on today?"))
        voice.receivers[0](.failed(.interrupted))
        precondition(model.stage == .heard && model.transcript == "What should I focus on today?")
        precondition(model.useQuestion() == "What should I focus on today?")
        precondition(model.stage == .idle && model.transcript.isEmpty)
        precondition(model.useQuestion() == nil, "A draft is handed off once")
        voice.receivers[0](.final("late words"))
        precondition(model.transcript.isEmpty, "Cancelled recognizer must not repopulate a draft")

        // Done keeps the last partial if the speech engine never responds with a final result.
        model.begin(locale: .current)
        await wait { model.stage == .listening }
        voice.receivers.last?(.partial("Keep these words"))
        model.finish()
        await wait { model.stage == .heard }
        precondition(model.transcript == "Keep these words")

        // Callbacks from an earlier generation cannot interrupt the replacement recording.
        let old = voice.receivers.last!
        model.begin(locale: .current)
        await wait { model.stage == .listening }
        old(.final("stale")); old(.failed(.interrupted))
        precondition(model.stage == .listening && model.transcript.isEmpty)
        model.finish()
        await wait { model.stage == .failed(.noSpeech) }

        // A final result can arrive synchronously when Done stops the audio engine.
        voice.onFinish = { voice.receivers.last?(.final("Final on stop")) }
        model.begin(locale: .current)
        await wait { model.stage == .listening }
        model.finish()
        precondition(model.stage == .heard && model.transcript == "Final on stop")
        voice.onFinish = nil

        // Platform interruption/error preserves heard text for review, never auto-submits.
        model.begin(locale: .current)
        await wait { model.stage == .listening }
        voice.receivers.last?(.partial("Some words"))
        voice.onCancel = { voice.receivers.last?(.failed(.interrupted)) }
        voice.receivers.last?(.failed(.interrupted))
        precondition(model.stage == .heard && model.transcript == "Some words")
        voice.onCancel = nil
        model.begin(locale: .current)
        await wait { model.stage == .listening }
        voice.receivers.last?(.failed(.interrupted))
        precondition(model.stage == .failed(.interrupted))
        precondition(model.useQuestion() == nil)

        // Both denial and device restrictions avoid touching capture.
        let denied = FakeVoice()
        let deniedModel = VoiceInputModel(driver: denied)
        denied.permission = .denied
        deniedModel.begin(locale: .current)
        await wait { deniedModel.stage == .failed(.permission) }
        denied.permission = .restricted
        deniedModel.begin(locale: .current)
        await wait { deniedModel.stage == .failed(.restricted) }
        precondition(denied.starts == 0)
        denied.permission = .allowed; denied.startError = .unavailable
        deniedModel.begin(locale: .current)
        await wait { deniedModel.stage == .failed(.unavailable) }

        // Dismissing or switching accounts while the system prompt is open cannot open capture.
        let delayed = FakeVoice(); delayed.waitsForPermission = true
        let delayedModel = VoiceInputModel(driver: delayed)
        delayedModel.begin(locale: .current)
        await wait { delayed.permissionRequests.count == 1 }
        delayedModel.cancel()
        delayed.permissionRequests[0].resume(returning: .allowed)
        await Task.yield()
        precondition(delayed.starts == 0 && delayedModel.stage == .idle)
        delayedModel.begin(locale: .current)
        await wait { delayed.permissionRequests.count == 2 }
        delayedModel.begin(locale: .current)
        await wait { delayed.permissionRequests.count == 3 }
        delayed.permissionRequests[1].resume(returning: .denied)
        delayed.permissionRequests[2].resume(returning: .allowed)
        await wait { delayedModel.stage == .listening }
        precondition(delayed.starts == 1)
        delayedModel.cancel()

        // Recording has a hard limit; silent recognizers also reach a bounded failure state.
        let bounded = FakeVoice()
        let boundedModel = VoiceInputModel(driver: bounded, limit: .milliseconds(10), settle: .milliseconds(10))
        boundedModel.begin(locale: .current)
        await wait { boundedModel.stage == .failed(.noSpeech) }
        precondition(bounded.finishes == 1)
        boundedModel.begin(locale: .current)
        await wait { boundedModel.stage == .listening }
        bounded.receivers.last?(.partial(String(repeating: "a", count: 7000)))
        precondition(boundedModel.transcript.count == 6000)
        boundedModel.cancel()
        try? await Task.sleep(for: .milliseconds(35))
        precondition(boundedModel.stage == .idle && boundedModel.transcript.isEmpty)
        model.cancel(); deniedModel.cancel()
        print("Voice checks passed: permissions, partial/final words, review-only handoff, cancellation, stale callbacks, interruptions and time limits.")
    }
}
