import Foundation
import Observation

enum VoicePermission: Sendable { case allowed, denied, restricted }
enum VoiceFailure: Error, Equatable, Sendable {
    case permission, restricted, unavailable, noSpeech, interrupted

    var message: String {
        switch self {
        case .permission: "Allow the microphone and speech recognition to ask with your voice."
        case .restricted: "Voice input is restricted on this phone. You can still type your question."
        case .unavailable: "Voice input isn't available in the app on this phone."
        case .noSpeech: "I didn't catch anything. Tap to try again."
        case .interrupted: "Something interrupted the microphone. Try again."
        }
    }
}
enum VoiceEvent: Sendable { case partial(String), final(String), failed(VoiceFailure) }

@MainActor
protocol VoiceInputDriver: AnyObject {
    func authorize() async -> VoicePermission
    func start(locale: Locale, receive: @escaping @MainActor (VoiceEvent) -> Void) throws
    func finish()
    func cancel()
}

/// Process-only dictation. The only output is a reviewed draft; this model cannot submit Ask.
@MainActor @Observable
final class VoiceInputModel {
    enum Stage: Equatable { case idle, requesting, listening, finishing, heard, failed(VoiceFailure) }
    private(set) var stage: Stage = .idle
    private(set) var transcript = ""
    private let driver: any VoiceInputDriver
    private let limit: Duration
    private let settle: Duration
    private var generation = UUID()
    private var permissionTask: Task<Void, Never>?
    private var limitTask: Task<Void, Never>?
    private var settleTask: Task<Void, Never>?

    init(driver: any VoiceInputDriver, limit: Duration = .seconds(55), settle: Duration = .seconds(1.2)) {
        self.driver = driver
        self.limit = limit
        self.settle = settle
    }

    var isRecording: Bool { stage == .listening || stage == .finishing }

    func begin(locale: Locale) {
        cancel()
        let epoch = generation
        stage = .requesting
        permissionTask = Task { [weak self] in
            guard let self else { return }
            let permission = await driver.authorize()
            guard generation == epoch, !Task.isCancelled else { return }
            switch permission {
            case .denied: complete(.failed(.permission)); return
            case .restricted: complete(.failed(.restricted)); return
            case .allowed: break
            }
            stage = .listening
            do {
                try driver.start(locale: locale) { [weak self] event in
                    guard let self, self.generation == epoch else { return }
                    self.receive(event)
                }
                guard generation == epoch, isRecording else { return }
                limitTask = Task { [weak self, limit] in
                    do { try await Task.sleep(for: limit) } catch { return }
                    guard let self, self.generation == epoch else { return }
                    self.finish()
                }
            } catch {
                complete(.failed(error as? VoiceFailure ?? .interrupted))
            }
        }
    }

    /// Stop capture immediately, then give recognition a short chance to return final words.
    func finish() {
        guard stage == .listening else { return }
        stage = .finishing
        limitTask?.cancel()
        driver.finish()
        guard stage == .finishing else { return }
        let epoch = generation
        settleTask = Task { [weak self, settle] in
            do { try await Task.sleep(for: settle) } catch { return }
            guard let self, self.generation == epoch else { return }
            self.complete(self.transcript.isEmpty ? .failed(.noSpeech) : .heard)
        }
    }

    func cancel() {
        generation = UUID()
        permissionTask?.cancel(); permissionTask = nil
        limitTask?.cancel(); limitTask = nil
        settleTask?.cancel(); settleTask = nil
        driver.cancel()
        transcript = ""
        stage = .idle
    }

    func useQuestion() -> String? {
        guard stage == .heard, !transcript.isEmpty else { return nil }
        let words = transcript
        cancel()
        return words
    }

    private func receive(_ event: VoiceEvent) {
        guard isRecording else { return }
        switch event {
        case .partial(let words): transcript = clean(words)
        case .final(let words):
            let final = clean(words)
            if !final.isEmpty { transcript = final }
            complete(transcript.isEmpty ? .failed(.noSpeech) : .heard)
        case .failed(let failure):
            // Preserve words already heard for review after a recognizer/network interruption.
            complete(transcript.isEmpty ? .failed(failure) : .heard)
        }
    }

    private func complete(_ result: Stage) {
        // Invalidate callbacks before cancelling the platform task, which may itself callback.
        generation = UUID()
        limitTask?.cancel(); limitTask = nil
        settleTask?.cancel(); settleTask = nil
        stage = result
        driver.cancel()
    }

    private func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(6000))
    }
}
