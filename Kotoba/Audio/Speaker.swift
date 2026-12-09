import AVFoundation
import Observation

/// Says a single word or sentence right away, for the play buttons in the lists.
@Observable
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var speakingText: String?
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?

    override init() {
        super.init()
        synth.delegate = self
    }

    func say(_ text: String, lang: SpeechLang = .ja, rate: Float = 0.9) {
        stop()
        AudioSessionSetup.activate()
        speakingText = text
        let clean = lang == .ja ? text.replacingOccurrences(of: " ", with: "") : text
        if lang == .ja, let url = Bundle.main.url(forResource: Voices.audioKey(clean), withExtension: "mp3"), let p = try? AVAudioPlayer(contentsOf: url) {
            player = p
            p.play()
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(p.duration))
                if self?.speakingText == text { self?.speakingText = nil }
            }
            return
        }
        let voice = Voices.voice(lang)
        let synth = synth
        // Built off the main thread, where looking up a voice can block.
        Task.detached(priority: .userInitiated) {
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
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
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
