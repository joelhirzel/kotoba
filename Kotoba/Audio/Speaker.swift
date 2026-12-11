import AVFoundation
import Observation

/// Says a single word or sentence right away, for the play buttons in the lists.
@Observable
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var speakingText: String?
    /// Called before a word is said, so the podcast can make room.
    @ObservationIgnored var willSpeak: (() -> Void)?
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    /// The text handed to the voice, to tell this word's end from the end of the one it cut off.
    @ObservationIgnored private var spoken: String?

    override init() {
        super.init()
        synth.delegate = self
    }

    /// `rate` is for the on-device voice. A recording plays at the speaker's own pace.
    func say(_ text: String, lang: SpeechLang = .ja, rate: Float = 0.9) {
        willSpeak?()
        stop()
        speakingText = text
        let clean = lang == .ja ? text.replacingOccurrences(of: " ", with: "") : text
        spoken = clean
        if lang == .ja, let url = Bundle.main.url(forResource: Voices.audioKey(clean), withExtension: "mp3"), let p = try? AVAudioPlayer(contentsOf: url) {
            AudioSessionSetup.activate()
            player = p
            p.play()
            debugLog("recorded, tapped: \(clean)")
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(p.duration))
                if self?.speakingText == text { self?.speakingText = nil }
            }
            return
        }
        let voice = Voices.voice(lang)
        let synth = synth
        // Off the main thread: looking up a voice and waking the audio system can both block,
        // and a tap or swipe right after must not wait for them.
        Task.detached(priority: .userInitiated) {
            AudioSessionSetup.activate()
            let u = AVSpeechUtterance(string: clean)
            u.voice = voice ?? AVSpeechSynthesisVoice(language: lang.rawValue)
            u.rate = AVSpeechUtteranceDefaultSpeechRate * rate
            synth.speak(u)
        }
    }

    func stop() {
        player?.stop()
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        speakingText = nil
        spoken = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let said = utterance.speechString
        Task { @MainActor in self.ended(said) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let said = utterance.speechString
        Task { @MainActor in self.ended(said) }
    }

    /// The word that was cut off reports its end after the next one has started: only the current one counts.
    private func ended(_ said: String) {
        guard said == spoken else { return }
        speakingText = nil
        spoken = nil
    }
}

nonisolated enum AudioSessionSetup {
    /// Plays even with the silent switch on, and keeps going with the screen locked.
    static func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
    }
}
