import AVFoundation
import Foundation

/// Audio playback: AVPlayer for worship playlists (placeholder streams until
/// licensed recordings replace them — see README) and for the Pro human-voice
/// Audio Bible (World English Bible read by Winfred W. Henson, public domain,
/// streamed per chapter from eBible.org; falls back to text-to-speech if a
/// stream fails). AVSpeechSynthesizer covers devotionals and guided sessions.
@MainActor
final class AudioManager: NSObject, ObservableObject {
    @Published private(set) var nowPlayingTitle: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var isSpeaking = false
    /// Human-voice chapter narration state ("GEN.1" style ref key).
    @Published private(set) var chapterAudioRef: String?
    @Published private(set) var chapterAudioTitle: String?
    @Published private(set) var isChapterPlaying = false
    @Published private(set) var isChapterLoading = false

    private var player: AVPlayer?
    private var chapterPlayer: AVPlayer?
    private var chapterMonitorTask: Task<Void, Never>?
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
        stopChapterAudio()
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

    // MARK: Human-voice Audio Bible (Pro)
    /// Streams the real narration for one chapter. If the stream fails to
    /// load within a few seconds, falls back to text-to-speech for the same
    /// chapter so listening never just breaks.
    func playChapterAudio(url: URL, title: String, refKey: String, fallbackText: String) {
        stopMusic()
        stopSpeaking()
        chapterMonitorTask?.cancel()
        let item = AVPlayerItem(url: url)
        chapterPlayer = AVPlayer(playerItem: item)
        chapterAudioRef = refKey
        chapterAudioTitle = title
        isChapterLoading = true
        isChapterPlaying = true
        chapterPlayer?.play()
        chapterMonitorTask = Task { [weak self] in
            var waited = 0.0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard let self, self.chapterAudioRef == refKey,
                      let current = self.chapterPlayer?.currentItem else { return }
                if current.status == .failed {
                    if self.isChapterPlaying {
                        self.fallbackToSpeech(refKey: refKey, text: fallbackText)
                    } else {
                        self.stopChapterAudio()
                    }
                    return
                }
                if current.status == .readyToPlay {
                    self.isChapterLoading = false
                    let duration = current.duration.seconds
                    if duration.isFinite, duration > 0,
                       current.currentTime().seconds >= duration - 0.25 {
                        self.stopChapterAudio()
                        return
                    }
                } else {
                    waited += 0.3
                    if waited >= 10, self.isChapterPlaying {
                        self.fallbackToSpeech(refKey: refKey, text: fallbackText)
                        return
                    }
                }
            }
        }
    }

    private func fallbackToSpeech(refKey: String, text: String) {
        chapterPlayer?.pause()
        chapterPlayer = nil
        isChapterPlaying = false
        isChapterLoading = false
        chapterAudioTitle = nil
        // Keep chapterAudioRef so the reader button can stop the speech.
        speak(text)
    }

    func toggleChapterAudio() {
        guard let chapterPlayer else { return }
        if isChapterPlaying {
            chapterPlayer.pause()
        } else {
            chapterPlayer.play()
        }
        isChapterPlaying.toggle()
    }

    func stopChapterAudio() {
        chapterMonitorTask?.cancel()
        chapterMonitorTask = nil
        chapterPlayer?.pause()
        chapterPlayer = nil
        chapterAudioRef = nil
        chapterAudioTitle = nil
        isChapterPlaying = false
        isChapterLoading = false
    }

    // MARK: Speech (devotionals/sessions TTS; Audio Bible fallback)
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
                self?.stopChapterAudio()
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
