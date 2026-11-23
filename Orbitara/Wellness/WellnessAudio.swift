import AVFoundation
import Observation
import SwiftUI
import UIKit

/// One foreground-only player. Audio is bundled, never streamed; thoughts never enter here.
@Observable
final class WellnessAudio {
    private(set) var isPlaying = false
    private(set) var error: String?
    private var player: AVAudioPlayer?
    private var resource: String?
    private var sessionActive = false

    func play(_ name: String, volume: Float) -> Bool {
        error = nil
        do {
            if resource != name || player == nil {
                stop()
                guard let url = Bundle.main.url(forResource: name, withExtension: "mp3") else {
                    error = "This audio couldn’t be opened. Please try again."
                    return false
                }
                player = try AVAudioPlayer(contentsOf: url)
                player?.numberOfLoops = -1
                resource = name
            }
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            sessionActive = true
            player?.volume = 0
            guard player?.play() == true else {
                stop()
                error = "Audio is unavailable right now. Please try again."
                return false
            }
            player?.setVolume(volume, fadeDuration: 1.5)
            isPlaying = true
            return true
        } catch {
            stop()
            self.error = "Audio is unavailable right now. Please try again."
            return false
        }
    }

    /// Changes the level of what is playing, at once (the listener is moving a slider).
    func setVolume(_ volume: Float) {
        player?.volume = volume
    }

    func pause() {
        player?.pause()
        isPlaying = false
        deactivate()
    }

    func stop() {
        player?.stop()
        player = nil
        resource = nil
        isPlaying = false
        error = nil
        deactivate()
    }

    private func deactivate() {
        guard sessionActive else { return }
        sessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct WellnessKeepAwake: ViewModifier {
    let active: Bool
    @State private var previous: Bool?

    func body(content: Content) -> some View {
        content.onChange(of: active, initial: true) {
            if active, previous == nil {
                previous = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
            } else if !active {
                restore()
            }
        }
        .onDisappear(perform: restore)
    }

    private func restore() {
        guard let previous else { return }
        UIApplication.shared.isIdleTimerDisabled = previous
        self.previous = nil
    }
}
