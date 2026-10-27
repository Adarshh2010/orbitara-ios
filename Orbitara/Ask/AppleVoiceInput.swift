@preconcurrency import AVFoundation
@preconcurrency import Speech

/// Apple's live recognizer; microphone buffers are never written to disk or sent to Orbitara.
@MainActor
final class AppleVoiceInput: VoiceInputDriver {
    private var engine: AVAudioEngine?
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var observers: [NSObjectProtocol] = []
    private var hasTap = false
    private var ownsAudioSession = false

    func authorize() async -> VoicePermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .restricted: return .restricted
        case .denied: return .denied
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .audio) else { return .denied }
        case .authorized: break
        @unknown default: return .denied
        }
        guard !Task.isCancelled else { return .denied }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        switch status {
        case .authorized: return .allowed
        case .restricted: return .restricted
        default: return .denied
        }
    }

    func start(locale: Locale, receive: @escaping @MainActor (VoiceEvent) -> Void) throws {
        cancel()
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw VoiceFailure.unavailable
        }
        self.recognizer = recognizer
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true)
            ownsAudioSession = true
            let engine = AVAudioEngine()
            self.engine = engine
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            self.request = request
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceFailure.unavailable }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            hasTap = true
            task = recognizer.recognitionTask(with: request) { result, error in
                // Speech calls back on its own queue. Only value types cross to the UI actor.
                let words = result?.bestTranscription.formattedString
                let final = result?.isFinal ?? false
                let failed = error != nil
                Task { @MainActor in
                    if let words { receive(final ? .final(words) : .partial(words)) }
                    if failed { receive(.failed(.interrupted)) }
                }
            }
            for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                         AVAudioSession.mediaServicesWereResetNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: session, queue: .main) { notification in
                    if notification.name == AVAudioSession.interruptionNotification {
                        let kind = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                        guard kind == AVAudioSession.InterruptionType.began.rawValue else { return }
                    }
                    if notification.name == AVAudioSession.routeChangeNotification {
                        let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                        // Activating our own recording category also posts a route change.
                        guard reason != AVAudioSession.RouteChangeReason.categoryChange.rawValue else { return }
                    }
                    Task { @MainActor in receive(.failed(.interrupted)) }
                })
            }
            engine.prepare()
            try engine.start()
        } catch {
            cancel()
            throw error
        }
    }

    func finish() {
        removeObservers()
        stopCapture()
        request?.endAudio()
        // Keep recognition alive for its final result; the model owns the bounded wait.
    }

    func cancel() {
        removeObservers()
        stopCapture()
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        recognizer = nil
        engine = nil
    }

    private func removeObservers() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    private func stopCapture() {
        engine?.stop()
        if hasTap { engine?.inputNode.removeTap(onBus: 0); hasTap = false }
        if ownsAudioSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            ownsAudioSession = false
        }
    }
}
