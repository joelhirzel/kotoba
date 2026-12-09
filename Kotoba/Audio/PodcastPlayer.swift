import AVFoundation
import MediaPlayer
import Observation

/// The podcast loop: English, a pause to answer, then the Japanese twice. Keeps going with the screen locked.
@Observable
final class PodcastPlayer {
    enum Mode: String, CaseIterable, Identifiable {
        case chores = "Chores"
        case sleep = "Sleep"
        var id: String { rawValue }
    }

    enum Step: Equatable {
        case english, answerGap, japanese(Int), example, rest
    }

    struct Source: Equatable {
        var title: String
        var kana: String
        var color: String
        var wordIDs: [String]
    }

    private(set) var source: Source?
    private(set) var queue: [Word] = []
    private(set) var index = 0
    private(set) var isPlaying = false
    private(set) var step: Step = .rest
    private(set) var sleepEnd: Date?

    var mode: Mode = .chores {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "podcast.mode") }
    }
    var speed: Double = 0.9 {
        didSet { UserDefaults.standard.set(speed, forKey: "podcast.speed") }
    }
    var answerGap: Double = 3 {
        didSet { UserDefaults.standard.set(answerGap, forKey: "podcast.gap") }
    }
    var withExamples = false {
        didSet { UserDefaults.standard.set(withExamples, forKey: "podcast.examples") }
    }

    private let engine = AudioEngine()
    private var loop: Task<Void, Never>?

    init() {
        let d = UserDefaults.standard
        if let m = d.string(forKey: "podcast.mode"), let mode = Mode(rawValue: m) { self.mode = mode }
        if d.object(forKey: "podcast.speed") != nil { speed = d.double(forKey: "podcast.speed") }
        if d.object(forKey: "podcast.gap") != nil { answerGap = d.double(forKey: "podcast.gap") }
        withExamples = d.bool(forKey: "podcast.examples")
        setUpRemoteCommands()
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue {
                Task { @MainActor in self?.pause() }
            }
        }
    }

    var current: Word? { queue.indices.contains(index) ? queue[index] : nil }
    var upNext: Word? { queue.isEmpty ? nil : queue[(index + 1) % queue.count] }
    var hasQueue: Bool { !queue.isEmpty }

    // MARK: Controls

    func load(_ source: Source, words: [Word], startAt: Int = 0, autoplay: Bool = true) {
        stopLoop()
        self.source = source
        queue = words
        index = min(max(startAt, 0), max(words.count - 1, 0))
        step = .rest
        updateNowPlaying()
        if autoplay { play() }
    }

    func play() {
        guard !queue.isEmpty else { return }
        isPlaying = true
        engine.setVolume(1)
        engine.start()
        if loop == nil { startLoop() }
        updateNowPlaying()
    }

    func pause() {
        isPlaying = false
        engine.pause()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func next() { jump(to: index + 1) }

    func previous() { jump(to: index - 1) }

    func jump(to i: Int) {
        guard !queue.isEmpty else { return }
        let wasPlaying = isPlaying
        stopLoop()
        index = (i % queue.count + queue.count) % queue.count
        step = .rest
        updateNowPlaying()
        if wasPlaying { play() }
    }

    func setSleepTimer(minutes: Int?) {
        sleepEnd = minutes.map { Date.now.addingTimeInterval(TimeInterval($0 * 60)) }
    }

    func close() {
        stopLoop()
        isPlaying = false
        engine.shutdown()
        queue = []
        source = nil
        sleepEnd = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: The loop

    private func stopLoop() {
        loop?.cancel()
        loop = nil
        engine.stop()
    }

    private func startLoop() {
        loop = Task { [weak self] in
            while let self, !Task.isCancelled {
                guard let word = self.current else { return }
                let parts = await self.parts(for: word)
                if Task.isCancelled { return }
                // Get the next word ready while this one plays.
                if let upcoming = self.upNext { Task { _ = await self.parts(for: upcoming) } }
                for (step, buffer) in parts {
                    self.step = step
                    let heard = await self.engine.play(buffer)
                    if !heard || Task.isCancelled { return }
                }
                if let end = self.sleepEnd, Date.now >= end {
                    await self.fadeOutAndPause()
                    return
                }
                self.index = (self.index + 1) % self.queue.count
                self.updateNowPlaying()
            }
        }
    }

    private func parts(for word: Word) async -> [(Step, AVAudioPCMBuffer)] {
        let sleep = mode == .sleep
        let rate = Float(sleep ? min(speed, 0.85) : speed)
        var out: [(Step, AVAudioPCMBuffer)] = []
        if let en = await engine.render(word.en, lang: .en, rate: rate) {
            out.append((.english, en))
        }
        out.append((.answerGap, engine.silence(sleep ? 1.2 : answerGap)))
        if let ja = await engine.render(word.speechText, lang: .ja, rate: rate) {
            out.append((.japanese(1), ja))
            out.append((.japanese(1), engine.silence(sleep ? 1.4 : 1.0)))
            out.append((.japanese(2), ja))
        }
        if withExamples, let ex = word.ex, let sentence = await engine.render(ex.kanji, lang: .ja, rate: rate * 0.95) {
            out.append((.example, engine.silence(0.8)))
            out.append((.example, sentence))
        }
        out.append((.rest, engine.silence(sleep ? 2.5 : 1.6)))
        return out
    }

    private func fadeOutAndPause() async {
        for i in stride(from: 10, through: 0, by: -1) {
            engine.setVolume(Float(i) / 10)
            try? await Task.sleep(for: .milliseconds(300))
        }
        sleepEnd = nil
        loop = nil
        pause()
        engine.setVolume(1)
    }

    // MARK: Lock screen

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.play()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.toggle()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let word = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "\(word.kana) · \(word.en)",
            MPMediaItemPropertyArtist: source?.title ?? "Kotoba",
            MPMediaItemPropertyAlbumTitle: "Kotoba · \(index + 1) of \(queue.count)",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
}
