import AVFoundation

nonisolated enum SpeechLang: String, Sendable {
    case ja = "ja-JP"
    case en = "en-US"
}

/// Picks the nicest installed voice. Downloaded "Enhanced" and "Premium" voices win over the default ones.
nonisolated enum Voices {
    static let jaKey = "voice.ja"
    static let enKey = "voice.en"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: [AVSpeechSynthesisVoice] = []

    /// Listing the voices blocks while it waits for the main thread, so it must never run there.
    /// Called once at launch; everything else reads the cached list.
    static func preload() {
        Task.detached(priority: .userInitiated) {
            let voices = AVSpeechSynthesisVoice.speechVoices()
            lock.withLock { cached = voices }
        }
    }

    static var isLoaded: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !cached.isEmpty
    }

    static func available(_ lang: SpeechLang) -> [AVSpeechSynthesisVoice] {
        lock.lock()
        let list = cached
        lock.unlock()
        let all = list.filter { $0.language == lang.rawValue }
        // Leave out the novelty voices (Bells, Bubbles…) and the robotic Eloquence ones.
        let regular = all.filter { $0.identifier.hasPrefix("com.apple.voice.") }
        return (regular.isEmpty ? all : regular).sorted { rank($0) > rank($1) }
    }

    static func voice(_ lang: SpeechLang) -> AVSpeechSynthesisVoice? {
        let key = lang == .ja ? jaKey : enKey
        let list = available(lang)
        if let id = UserDefaults.standard.string(forKey: key), let chosen = list.first(where: { $0.identifier == id }) {
            return chosen
        }
        return list.first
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

    /// A file-name-safe key for a piece of text: its UTF-8 bytes in hex. English has a mark of its own,
    /// because a word like "CD" can be written the same in both.
    static func audioKey(_ text: String, _ lang: SpeechLang = .ja) -> String {
        (lang == .en ? "en-" : "") + text.utf8.map { String(format: "%02x", $0) }.joined()
    }
}
