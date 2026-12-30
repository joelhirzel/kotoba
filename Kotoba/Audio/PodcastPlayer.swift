import AVFoundation
import MediaPlayer
import Observation

/// The podcast loop: English, a pause to answer, then the Japanese twice. Keeps going with the screen locked.
/// "Japanese only" is the other kind: example sentences back to back at the speaker's own pace, no English.
/// An episode is the third: a conversation, line after line, each in its speaker's voice.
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

    enum Style: Equatable {
        /// Word by word: English, a pause, the Japanese twice.
        case drill
        /// The example sentence of each word and nothing else, at normal speed.
        case sentences
        /// The lines of an episode, one after the other, and then it stops.
        case episode
    }

    struct Source: Equatable {
        var title: String
        var kana: String
        var color: String
        var wordIDs: [String]
        var style: Style = .drill
        /// What it was started from, so its row on the Listen page can show that it is playing.
        var key = ""
        /// Its picture, an SF Symbol.
        var symbol = "headphones"
    }

    private(set) var source: Source?
    private(set) var queue: [Word] = []
    /// The conversation that is loaded instead of words. `index` is then the line.
    private(set) var episode: Episode?
    private(set) var index = 0 {
        didSet { answerHeard = false }
    }
    /// The Japanese of the word at `index` has been said.
    private var answerHeard = false
    private(set) var isPlaying = false
    private(set) var step: Step = .rest
    private(set) var sleepEnd: Date?

    var mode: Mode = .chores {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "podcast.mode")
            settingsStamp += 1
            tellListening()
        }
    }
    var speed: Double = 0.9 {
        didSet {
            UserDefaults.standard.set(speed, forKey: "podcast.speed")
            settingsStamp += 1
        }
    }
    var answerGap: Double = 3 {
        didSet {
            UserDefaults.standard.set(answerGap, forKey: "podcast.gap")
            settingsStamp += 1
        }
    }
    var withExamples = false {
        didSet {
            UserDefaults.standard.set(withExamples, forKey: "podcast.examples")
            settingsStamp += 1
        }
    }

    /// What plays quietly under the words of a list. Never under sentences or episodes: those are for listening closely.
    var music: Music = .guitar {
        didSet {
            UserDefaults.standard.set(music.rawValue, forKey: "podcast.music")
            if isPlaying { playMusic() }
        }
    }

    /// An episode slower than it was spoken: 1 is the speakers' own pace.
    var episodeSpeed: Double = 1 {
        didSet { UserDefaults.standard.set(episodeSpeed, forKey: "podcast.episodeSpeed") }
    }
    /// Start an episode again when it is over, instead of stopping.
    var repeats = false {
        didSet { UserDefaults.standard.set(repeats, forKey: "podcast.repeat") }
    }

    private let engine: AudioEngine
    private let bed: MusicBed
    private var loop: Task<Void, Never>?
    /// Changes with speed, pause, mode and examples, so a word prepared with the old settings isn't used.
    private var settingsStamp = 0
    /// Lets the engine go a minute after a pause.
    private var idle: Task<Void, Never>?
    /// Told whenever something starts, stops, goes on to the next word or is played to fall asleep, also with the screen
    /// locked: whether it is played to learn. Falling asleep to it isn't.
    @ObservationIgnored var onListening: ((Bool) -> Void)?

    /// Playing when a call or an alarm cut in, so it picks up again afterwards.
    private var interrupted = false

    init() {
        engine = AudioEngine()
        bed = MusicBed(in: engine)
        let d = UserDefaults.standard
        if let m = d.string(forKey: "podcast.mode"), let mode = Mode(rawValue: m) { self.mode = mode }
        if d.object(forKey: "podcast.speed") != nil { speed = d.double(forKey: "podcast.speed") }
        if d.object(forKey: "podcast.gap") != nil { answerGap = d.double(forKey: "podcast.gap") }
        withExamples = d.bool(forKey: "podcast.examples")
        if let m = d.string(forKey: "podcast.music"), let music = Music(rawValue: m) { self.music = music }
        if d.object(forKey: "podcast.episodeSpeed") != nil { episodeSpeed = min(max(d.double(forKey: "podcast.episodeSpeed"), 0.5), 1) }
        repeats = d.bool(forKey: "podcast.repeat")
        setUpRemoteCommands()
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let mayResume = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            MainActor.assumeIsolated {
                guard let self else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue {
                    let was = self.isPlaying
                    self.pause()
                    self.interrupted = was
                } else if type == AVAudioSession.InterruptionType.ended.rawValue {
                    let resume = self.interrupted && mayResume
                    self.interrupted = false
                    if resume { self.play() }
                }
            }
        }
        // Headphones unplugged or switched off: stop instead of carrying on through the phone's speaker.
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { self?.pause() }
        }
        // The engine stops itself when the output changes (new headphones): say this word again there.
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying, !self.engine.isRunning else { return }
                self.jump(to: self.index)
            }
        }
    }

    var current: Word? { queue.indices.contains(index) ? queue[index] : nil }
    var sentencesOnly: Bool { source?.style == .sentences }
    /// Word by word with English: the only kind that has a sleep mix.
    var isDrill: Bool { source?.style == .drill }
    var currentLine: EpisodeLine? {
        guard let episode, episode.lines.indices.contains(index) else { return nil }
        return episode.lines[index]
    }
    /// What next and previous step through.
    var unit: String { episode != nil ? "line" : (sentencesOnly ? "sentence" : "word") }
    /// Words, sentences or lines in what is loaded.
    var count: Int { episode?.lines.count ?? queue.count }

    /// Chores is a quiz: the answer stays covered everywhere until it is spoken, or the player is paused.
    var hidesAnswer: Bool { isDrill && mode == .chores && isPlaying && !answerHeard }

    /// What is being said, for the bar above the tabs and the lock screen: the word and its meaning,
    /// the sentence or the line. Japanese only never shows English by itself.
    var line: String? {
        if let line = currentLine { return line.kana }
        guard let word = current else { return nil }
        if sentencesOnly { return word.ex?.kana ?? word.kana }
        return hidesAnswer ? word.en : "\(word.kana) · \(word.en)"
    }
    private var upNext: Word? { queue.isEmpty ? nil : queue[(index + 1) % queue.count] }
    var hasQueue: Bool { count > 0 }

    /// Who says a line and where it is from: "ルカ · Breakfast".
    private static func credit(_ line: EpisodeLine, in episode: Episode) -> String {
        [episode.speaker(line.who)?.name, episode.title].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Controls

    /// A conversation instead of words. It plays from the line it is given to the end.
    func load(_ episode: Episode, startAt: Int = 0, autoplay: Bool = true) {
        stopLoop()
        source = Source(title: episode.title, kana: episode.kana, color: episode.color ?? "yuzu", wordIDs: [], style: .episode, key: "episode:\(episode.id)", symbol: episode.symbol ?? "quote.bubble.fill")
        queue = []
        self.episode = episode
        index = min(max(startAt, 0), max(episode.lines.count - 1, 0))
        step = .rest
        updateNowPlaying()
        if autoplay { play() }
    }

    func load(_ source: Source, words: [Word], startAt: Int = 0, autoplay: Bool = true) {
        stopLoop()
        self.source = source
        episode = nil
        queue = words
        index = min(max(startAt, 0), max(words.count - 1, 0))
        step = .rest
        updateNowPlaying()
        if autoplay { play() }
    }

    func play() {
        guard hasQueue else { return }
        // A timer that ran out during a pause has nothing left to stop.
        if let end = sleepEnd, Date.now >= end { sleepEnd = nil }
        idle?.cancel()
        idle = nil
        // The engine was let go while paused, or the output changed: this word starts again.
        if !engine.isRunning {
            stopLoop()
            bed.stop()
        }
        guard engine.start() else {
            // Something else holds the audio (a call, Siri). Stay paused instead of pretending.
            isPlaying = false
            updateNowPlaying()
            return
        }
        isPlaying = true
        engine.setVolume(1)
        playMusic()
        if loop == nil {
            step = .rest
            answerHeard = false
            startLoop()
        }
        updateNowPlaying()
    }

    private func playMusic() {
        bed.play(isDrill ? music : .off)
    }

    /// The music takes a moment to fade, longer when the sleep timer has run out.
    func pause(musicFade: Double = 0.4) {
        isPlaying = false
        interrupted = false
        engine.pause()
        bed.pause(over: musicFade)
        updateNowPlaying()
        // A paused engine keeps running and keeps the app awake. Let it go after a minute.
        idle?.cancel()
        idle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard let self, !Task.isCancelled, !self.isPlaying else { return }
            self.stopLoop()
            self.step = .rest
            self.bed.stop()
            self.engine.shutdown()
        }
    }

    func toggle() { isPlaying ? pause() : play() }

    func next() { jump(to: index + 1) }

    func previous() { jump(to: index - 1) }

    func jump(to i: Int) {
        guard hasQueue else { return }
        let wasPlaying = isPlaying
        stopLoop()
        index = (i % count + count) % count
        step = .rest
        updateNowPlaying()
        if wasPlaying { play() }
    }

    /// Says one line of the episode, from its start, and carries on from there. Also when paused.
    func hear(line i: Int) {
        guard episode != nil else { return }
        jump(to: i)
        play()
    }

    func setSleepTimer(minutes: Int?) {
        sleepEnd = minutes.map { Date.now.addingTimeInterval(TimeInterval($0 * 60)) }
        tellListening()
    }

    func close() {
        idle?.cancel()
        idle = nil
        stopLoop()
        isPlaying = false
        interrupted = false
        bed.stop()
        engine.shutdown()
        queue = []
        episode = nil
        source = nil
        sleepEnd = nil
        tellListening()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: The loop

    private func stopLoop() {
        loop?.cancel()
        loop = nil
        engine.stop()
    }

    private func startLoop() {
        if episode == nil { startWordLoop() } else { startEpisodeLoop() }
    }

    /// How long nothing is said between two lines of an episode, and before it starts again.
    static let lineGap = 0.6
    static let roundGap = 2.5

    /// An episode: one line after the other, each from its own recording, and at the end it stops
    /// at the first line again (or goes round, when asked to).
    private func startEpisodeLoop() {
        loop = Task { [weak self] in
            var ready: (index: Int, speed: Double, buffer: AVAudioPCMBuffer)?
            while let self, !Task.isCancelled {
                guard let episode = self.episode, let line = self.currentLine else { return }
                let i = self.index
                let speed = self.episodeSpeed
                let buffer: AVAudioPCMBuffer?
                if let ready, ready.index == i, ready.speed == speed {
                    buffer = ready.buffer
                } else {
                    buffer = await self.buffer(for: line, speed: speed)
                }
                ready = nil
                if Task.isCancelled { return }
                let last = i == episode.lines.count - 1
                let upcoming = last ? 0 : i + 1
                // Get the next line ready while this one is said.
                let prefetch = Task { await self.buffer(for: episode.lines[upcoming], speed: speed) }
                self.step = .example
                if let buffer {
                    let heard = await self.engine.play(buffer)
                    if !heard || Task.isCancelled {
                        prefetch.cancel()
                        return
                    }
                }
                self.step = .rest
                let over = last && !self.repeats
                let timeUp = self.sleepEnd.map { Date.now >= $0 } ?? false
                if over || timeUp {
                    prefetch.cancel()
                    if timeUp { self.sleepEnd = nil }
                    self.index = upcoming
                    self.loop = nil
                    self.pause()
                    return
                }
                let heard = await self.engine.play(self.engine.silence(last ? Self.roundGap : Self.lineGap))
                if !heard || Task.isCancelled {
                    prefetch.cancel()
                    return
                }
                let next = await prefetch.value
                // Skipped, closed or reloaded while the next line was being prepared: this loop is over.
                if Task.isCancelled || self.episode?.id != episode.id { return }
                if let next { ready = (upcoming, speed, next) }
                self.index = upcoming
                self.updateNowPlaying()
            }
        }
    }

    /// The recording of a line. Without one the voice on the phone reads it, so there is never a hole.
    private func buffer(for line: EpisodeLine, speed: Double) async -> AVAudioPCMBuffer? {
        if let recorded = await engine.recording(line.audio, rate: Float(speed)) { return recorded }
        return await engine.render(line.text, voice: Voices.voice(.ja), lang: .ja, rate: Float(0.95 * speed), recordedRate: Float(speed))
    }

    private func startWordLoop() {
        loop = Task { [weak self] in
            var ready: (id: String, stamp: Int, parts: [(Step, AVAudioPCMBuffer)])?
            while let self, !Task.isCancelled {
                guard let word = self.current else { return }
                let parts: [(Step, AVAudioPCMBuffer)]
                if let ready, ready.id == word.id, ready.stamp == self.settingsStamp {
                    parts = ready.parts
                } else {
                    parts = await self.parts(for: word)
                }
                ready = nil
                if Task.isCancelled { return }
                // Get the next word ready while this one plays.
                let upcoming = self.upNext
                let stamp = self.settingsStamp
                let prefetch = Task { upcoming == nil ? nil : await self.parts(for: upcoming!) }
                for (step, buffer) in parts {
                    self.step = step
                    if step == .japanese(1), !self.answerHeard {
                        self.answerHeard = true
                        // The lock screen gets the answer now, not before.
                        self.updateNowPlaying()
                    }
                    let heard = await self.engine.play(buffer)
                    if !heard || Task.isCancelled {
                        prefetch.cancel()
                        return
                    }
                }
                let next = await prefetch.value
                // Skipped, closed or reloaded while the next word was being prepared: this loop is over.
                if Task.isCancelled || self.queue.isEmpty { return }
                if let upcoming, let next { ready = (upcoming.id, stamp, next) }
                if let end = self.sleepEnd, Date.now >= end {
                    self.sleepEnd = nil
                    self.loop = nil
                    self.pause(musicFade: 5)
                    return
                }
                self.index = (self.index + 1) % self.queue.count
                // Sentences come in a new order each time round, so it isn't the order that is remembered.
                if self.sentencesOnly, self.index == 0, self.queue.count > 2 {
                    let last = self.queue.last
                    repeat { self.queue.shuffle() } while self.queue.first == last
                }
                self.updateNowPlaying()
            }
        }
    }

    /// How long nothing is said between two sentences.
    static let sentenceGap = 0.9

    private func parts(for word: Word) async -> [(Step, AVAudioPCMBuffer)] {
        if sentencesOnly {
            // The recording as it is: normal speaking speed, whatever the speed of the word drill.
            guard let ex = word.ex,
                  let b = await engine.render(ex.kanji, voice: Voices.voice(.ja), lang: .ja, rate: 0.95, recordedRate: 1) else {
                return [(.rest, engine.silence(0.2))]
            }
            return [(.example, b), (.rest, engine.silence(Self.sentenceGap))]
        }
        let sleep = mode == .sleep
        let rate = Float(sleep ? min(speed, 0.85) : speed)
        let ja = Voices.voice(.ja)
        let en = Voices.voice(.en)
        var out: [(Step, AVAudioPCMBuffer)] = []
        if let b = await engine.render(word.en, voice: en, lang: .en, rate: rate) {
            out.append((.english, b))
        }
        out.append((.answerGap, engine.silence(sleep ? 1.2 : answerGap)))
        if let b = await engine.render(word.speechText, voice: ja, lang: .ja, rate: rate) {
            out.append((.japanese(1), b))
            out.append((.japanese(1), engine.silence(sleep ? 1.4 : 1.0)))
            out.append((.japanese(2), b))
        }
        // The on-device voice rushes sentences, so it gets a little less speed. A recording doesn't need that.
        if withExamples, let ex = word.ex, let b = await engine.render(ex.kanji, voice: ja, lang: .ja, rate: rate * 0.95, recordedRate: rate) {
            out.append((.example, engine.silence(0.8)))
            out.append((.example, b))
        }
        out.append((.rest, engine.silence(sleep ? 2.5 : 1.6)))
        debugLog("parts for \(word.kana): \(out.count)")
        return out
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

    private func tellListening() {
        onListening?(isPlaying && sleepEnd == nil && !(isDrill && mode == .sleep))
    }

    private func updateNowPlaying() {
        tellListening()
        guard let title = line else { return }
        var artist = source?.title ?? "Kotoba"
        if let episode, let line = currentLine {
            artist = Self.credit(line, in: episode)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPMediaItemPropertyAlbumTitle: "Kotoba · \(index + 1) of \(count)",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
}
