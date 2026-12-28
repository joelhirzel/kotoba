import AVFoundation

/// Quiet music under the words, so the pauses aren't empty. The tracks are made with Tools/prepare_music.py.
nonisolated enum Music: String, CaseIterable, Identifiable {
    case off, guitar, lofi, game, piano

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: "Off"
        case .guitar: "Guitar"
        case .lofi: "Lo-fi"
        case .game: "Cosy game"
        case .piano: "Piano"
        }
    }

    var url: URL? { Bundle.main.url(forResource: "music-\(rawValue)", withExtension: "m4a") }

    /// The styles that are in this copy of the app. Empty without the recordings: then there is nothing to choose.
    static let styles = allCases.filter { $0.url != nil }

    /// Every track is equally loud. This puts it well below the voice, and it stays there: music that
    /// swells in each pause is restless.
    static let volume: Float = 0.1
}

/// Plays one track round and round beside the voice, in the same engine.
final class MusicBed {
    private let node = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private(set) var playing: Music = .off
    private var fading: Task<Void, Never>?
    /// Changes when the node is emptied, so the end of a dropped track doesn't line up another round.
    private var round = 0

    init(in engine: AudioEngine) {
        engine.attach(node, format: AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!)
        node.volume = 0
    }

    /// The engine has to be running. The track that is on already carries on where it is.
    func play(_ music: Music) {
        guard music != .off, let url = music.url else { return pause() }
        if file != nil, music != playing, node.volume > 0 {
            // Another style while one is on: that one goes first.
            fade(to: 0, over: 0.4) { [weak self] in
                self?.stop()
                self?.play(music)
            }
            return
        }
        if music != playing {
            stop()
            guard let file = try? AVAudioFile(forReading: url) else { return }
            self.file = file
            playing = music
            // Two rounds ahead, so there is always one waiting when the other ends.
            queueRound()
            queueRound()
            debugLog("music: \(music.rawValue)")
        }
        node.play()
        fade(to: Music.volume, over: 1.5)
    }

    func pause(over seconds: Double = 0.4) {
        guard file != nil else { return }
        fade(to: 0, over: seconds) { [node] in node.pause() }
    }

    /// Forgets the track. Needed when the engine has stopped: what was lined up is gone with it.
    func stop() {
        fading?.cancel()
        round += 1
        node.stop()
        node.volume = 0
        file = nil
        playing = .off
    }

    private func queueRound() {
        guard let file else { return }
        let round = round
        node.scheduleFile(file, at: nil, completionCallbackType: .dataConsumed) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.round == round else { return }
                self.queueRound()
            }
        }
    }

    private func fade(to target: Float, over seconds: Double, then done: (() -> Void)? = nil) {
        fading?.cancel()
        let from = node.volume
        let steps = max(Int(seconds * 50), 1)
        fading = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(20))
                guard let self, !Task.isCancelled else { return }
                self.node.volume = from + (target - from) * Float(step) / Float(steps)
            }
            done?()
        }
    }
}
