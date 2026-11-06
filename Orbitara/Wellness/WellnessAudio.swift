import AVFoundation
import Observation

/// One foreground-only player. Audio is bundled, never streamed; thoughts never enter here.
@Observable
final class WellnessAudio {
    private(set) var isPlaying = false
    private(set) var error: String?
    private var player: AVAudioPlayer?
    private var resource: String?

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
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func stop() {
        player?.stop()
        player = nil
        resource = nil
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
