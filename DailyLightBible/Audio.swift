import AVFoundation
import Foundation

/// Audio playback: AVPlayer for worship playlists (placeholder streams until
/// licensed recordings replace them — see README), AVSpeechSynthesizer for
/// devotionals, guided sessions, and the Pro audio Bible.
@MainActor
final class AudioManager: NSObject, ObservableObject {
    @Published private(set) var nowPlayingTitle: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var isSpeaking = false

    private var player: AVPlayer?
    private var backgroundPlayer: AVPlayer?
    private let synthesizer = AVSpeechSynthesizer()
    private var sleepTimer: Timer?

    override init() {
        super.init()
        synthesizer.delegate = self
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    // MARK: Music (placeholder streams)
    func play(track: Track) {
        guard let url = URL(string: track.url) else { return }
        player = AVPlayer(url: url)
        player?.play()
        nowPlayingTitle = track.title
        isPlaying = true
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
    }

    func stopMusic() {
        player?.pause()
        player = nil
        isPlaying = false
        nowPlayingTitle = nil
    }

    /// Quiet placeholder background music under guided sessions.
    func startBackgroundMusic() {
        guard backgroundPlayer == nil,
              let url = URL(string: "https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3") else { return }
        backgroundPlayer = AVPlayer(url: url)
        backgroundPlayer?.volume = 0.15
        backgroundPlayer?.play()
    }

    func stopBackgroundMusic() {
        backgroundPlayer?.pause()
        backgroundPlayer = nil
    }

    // MARK: Speech (TTS until licensed recordings exist)
    func speak(_ text: String) {
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
        isSpeaking = true
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    // MARK: Sleep timer
    func setSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        guard minutes > 0 else { return }
        sleepTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes) * 60, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.stopMusic()
                self?.stopSpeaking()
                self?.stopBackgroundMusic()
            }
        }
    }
}

extension AudioManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}
