import AVFoundation
import Foundation

/// Plays a WAV through the Mac's default output (never through the EVIL PET). One sample at a time.
@MainActor
final class SampleAudition: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = SampleAudition()

    /// The file playing now.
    @Published private(set) var playing: URL?
    /// Playback position, 0…1.
    @Published private(set) var progress: Double = 0
    @Published private(set) var error: String?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func toggle(_ url: URL) {
        if playing == url { stop() } else { play(url) }
    }

    func play(_ url: URL) {
        stop()
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.play()
            self.player = player
            playing = url
            error = nil
            timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } catch {
            self.error = "Cannot play “\(url.lastPathComponent)” on the Mac."
        }
    }

    func stop() {
        player?.stop()
        player = nil
        timer?.invalidate()
        timer = nil
        playing = nil
        progress = 0
    }

    /// Stops playback of anything on `volume` (before ejecting it).
    func stop(onVolume volume: URL) {
        if let playing, playing.path.hasPrefix(volume.path) { stop() }
    }

    private func tick() {
        guard let player, player.duration > 0 else { return }
        progress = player.currentTime / player.duration
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}
