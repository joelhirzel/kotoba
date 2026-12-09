import AVFoundation

nonisolated enum SpeechLang: String, Sendable {
    case ja = "ja-JP"
    case en = "en-US"
}

/// Picks the nicest installed voice. Downloaded "Enhanced" and "Premium" voices win over the default ones.
nonisolated enum Voices {
    static let jaKey = "voice.ja"
    static let enKey = "voice.en"

    static func available(_ lang: SpeechLang) -> [AVSpeechSynthesisVoice] {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == lang.rawValue }
        // Leave out the novelty voices (Bells, Bubbles…) and the robotic Eloquence ones.
        let regular = all.filter { $0.identifier.hasPrefix("com.apple.voice.") }
        return (regular.isEmpty ? all : regular).sorted { rank($0) > rank($1) }
    }

    static func voice(_ lang: SpeechLang) -> AVSpeechSynthesisVoice? {
        let key = lang == .ja ? jaKey : enKey
        if let id = UserDefaults.standard.string(forKey: key), let chosen = AVSpeechSynthesisVoice(identifier: id) {
            return chosen
        }
        return available(lang).first ?? AVSpeechSynthesisVoice(language: lang.rawValue)
    }

    static func label(_ voice: AVSpeechSynthesisVoice) -> String {
        switch voice.quality {
        case .premium: "\(voice.name) (Premium)"
        case .enhanced: "\(voice.name) (Enhanced)"
        default: voice.name
        }
    }

    private static func rank(_ v: AVSpeechSynthesisVoice) -> Int {
        let quality = switch v.quality {
        case .premium: 30
        case .enhanced: 20
        default: 10
        }
        // Calm, clear defaults when quality is equal.
        let favourite = ["Kyoko", "O-ren", "Samantha", "Ava", "Zoe"].contains(v.name) ? 1 : 0
        return quality + favourite
    }

    /// Recorded audio, if a file was generated for this text (see Tools/make_audio.py).
    static func recording(for text: String) -> URL? {
        Bundle.main.url(forResource: audioKey(text), withExtension: "mp3", subdirectory: "Audio")
            ?? Bundle.main.url(forResource: audioKey(text), withExtension: "mp3")
    }

    /// A file-name-safe key for a piece of Japanese text: its UTF-8 bytes in hex.
    static func audioKey(_ text: String) -> String {
        text.utf8.map { String(format: "%02x", $0) }.joined()
    }
}
