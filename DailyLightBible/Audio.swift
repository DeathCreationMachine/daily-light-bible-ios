import AVFoundation
import Foundation
import MediaPlayer

/// Audio playback: AVPlayer for worship playlists (historic public-domain
/// hymn recordings streamed from Internet Archive — see Content.swift)
/// and for the Pro human-voice Audio Bible (World English Bible read by
/// Winfred W. Henson, public domain, streamed per chapter from
/// eBible.org). If a narration stream fails, playback falls back to
/// text-to-speech and `chapterNotice` tells the user — never silently.
/// AVSpeechSynthesizer covers devotionals and guided sessions.
/// Chapter audio publishes Now Playing info and lock-screen controls
/// (play/pause, seek, next chapter).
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
    /// User-visible note when narration fell back to the device voice.
    @Published private(set) var chapterNotice: String?
    @Published private(set) var chapterPosition: Double = 0
    @Published private(set) var chapterDuration: Double = 0
    @Published private(set) var chapterRate: Float = 1.0

    /// Set by the reader so lock-screen / in-app "next" can advance.
    var onNextChapter: (() -> Void)?

    private var player: AVPlayer?
    private var chapterPlayer: AVPlayer?
    private var chapterMonitorTask: Task<Void, Never>?
    private var backgroundPlayer: AVPlayer?
    private let synthesizer = AVSpeechSynthesizer()
    private var sleepTimer: Timer?
    private var remoteCommandsConfigured = false

    override init() {
        super.init()
        synthesizer.delegate = self
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    // MARK: Music (public-domain hymns)
    func play(track: Track) {
        stopChapterAudio()
        guard let url = URL(string: track.url) else { return }
        player = AVPlayer(url: url)
        player?.play()
        nowPlayingTitle = "\(track.title) · \(track.artist)"
        isPlaying = true
        updateNowPlaying(title: track.title, artist: track.artist,
                         elapsed: 0, duration: Double(track.minutes * 60),
                         rate: 1)
        configureRemoteCommands()
    }

    func togglePlayPause() {
        if chapterPlayer != nil {
            toggleChapterAudio()
            return
        }
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
        updateNowPlayingRate(isPlaying ? 1 : 0)
    }

    func stopMusic() {
        player?.pause()
        player = nil
        isPlaying = false
        nowPlayingTitle = nil
        if chapterPlayer == nil { clearNowPlaying() }
    }

    /// Quiet hymn under guided sessions (Abide with Me, Henry Burr 1917,
    /// public domain via Internet Archive).
    func startBackgroundMusic() {
        guard backgroundPlayer == nil,
              let url = URL(string: "https://archive.org/download/columbia-a-2589-a-abide-with-me/Columbia%20A2589A%20-%20Abide%20with%20Me%20-%203.0%20CT%20800N-16%20EQ.mp3")
        else { return }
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
    /// load within a few seconds, falls back to text-to-speech for the
    /// same chapter and sets `chapterNotice` so the user knows.
    func playChapterAudio(url: URL, title: String, refKey: String, fallbackText: String) {
        stopMusic()
        stopSpeaking()
        chapterMonitorTask?.cancel()
        let item = AVPlayerItem(url: url)
        chapterPlayer = AVPlayer(playerItem: item)
        chapterAudioRef = refKey
        chapterAudioTitle = title
        chapterNotice = nil
        chapterPosition = 0
        chapterDuration = 0
        isChapterLoading = true
        isChapterPlaying = true
        chapterPlayer?.play()
        chapterPlayer?.rate = chapterRate
        configureRemoteCommands()
        updateNowPlaying(title: title, artist: "World English Bible",
                         elapsed: 0, duration: 0, rate: chapterRate)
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
                    self.chapterPosition = current.currentTime().seconds
                    if duration.isFinite, duration > 0 {
                        self.chapterDuration = duration
                        if current.currentTime().seconds >= duration - 0.25 {
                            self.stopChapterAudio()
                            return
                        }
                    }
                    self.updateNowPlaying(
                        title: self.chapterAudioTitle ?? title,
                        artist: "World English Bible",
                        elapsed: self.chapterPosition,
                        duration: self.chapterDuration,
                        rate: self.isChapterPlaying ? self.chapterRate : 0)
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
        chapterNotice = L10n.current.t("The narration recording couldn't load, so this chapter is being read by your device voice instead.")
        clearNowPlaying()
        // Keep chapterAudioRef so the reader button can stop the speech.
        speak(text)
    }

    /// TTS path when no human recording exists for a book — also announced.
    func speakChapterFallback(refKey: String, text: String) {
        chapterAudioRef = refKey
        chapterNotice = L10n.current.t("No human recording for this book yet, so this chapter is being read by your device voice.")
        speak(text)
    }

    func toggleChapterAudio() {
        guard let chapterPlayer else { return }
        if isChapterPlaying {
            chapterPlayer.pause()
        } else {
            chapterPlayer.play()
            chapterPlayer.rate = chapterRate
        }
        isChapterPlaying.toggle()
        updateNowPlayingRate(isChapterPlaying ? chapterRate : 0)
    }

    func seekChapter(to seconds: Double) {
        guard let chapterPlayer else { return }
        let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        chapterPlayer.seek(to: target)
        chapterPosition = max(0, seconds)
    }

    func skipChapter(by delta: Double) {
        seekChapter(to: chapterPosition + delta)
    }

    func setChapterRate(_ rate: Float) {
        chapterRate = rate
        if isChapterPlaying {
            chapterPlayer?.rate = rate
        }
        updateNowPlayingRate(isChapterPlaying ? rate : 0)
    }

    func stopChapterAudio() {
        chapterMonitorTask?.cancel()
        chapterMonitorTask = nil
        chapterPlayer?.pause()
        chapterPlayer = nil
        chapterAudioRef = nil
        chapterAudioTitle = nil
        chapterNotice = nil
        chapterPosition = 0
        chapterDuration = 0
        isChapterPlaying = false
        isChapterLoading = false
        onNextChapter = nil
        if player == nil { clearNowPlaying() }
    }

    // MARK: Now Playing / lock-screen controls

    private func configureRemoteCommands() {
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.chapterPlayer != nil, !self.isChapterPlaying {
                    self.toggleChapterAudio()
                } else if self.player != nil, !self.isPlaying {
                    self.togglePlayPause()
                }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.chapterPlayer != nil, self.isChapterPlaying {
                    self.toggleChapterAudio()
                } else if self.player != nil, self.isPlaying {
                    self.togglePlayPause()
                }
            }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onNextChapter?() }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipChapter(by: 15) }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipChapter(by: -15) }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent
            else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seekChapter(to: position) }
            return .success
        }
    }

    private func updateNowPlaying(title: String, artist: String,
                                  elapsed: Double, duration: Double,
                                  rate: Float) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: rate,
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func updateNowPlayingRate(_ rate: Float) {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyPlaybackRate] = rate
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = chapterPosition
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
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
