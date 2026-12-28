@preconcurrency import AVFoundation
import os

/// Turns text into audio buffers and plays them back to back through one running audio engine.
/// The engine keeps playing (silence included) between words, so iOS keeps the podcast alive with the screen locked.
nonisolated final class AudioEngine: @unchecked Sendable {
    let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let renderSynth = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var pending: CheckedContinuation<Bool, Never>?
    /// Counts the buffers handed to `play`, so a late callback from a dropped buffer can't finish the next one.
    private var pendingID = 0
    /// False while paused: a buffer scheduled then must not start the sound again.
    private var wanted = false
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private var cacheOrder: [String] = []

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    /// Something else to play through the same engine, beside the voice.
    func attach(_ player: AVAudioPlayerNode, format: AVAudioFormat) {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    // MARK: Playback

    /// False when the engine couldn't start, e.g. while a phone call holds the audio.
    @discardableResult
    func start() -> Bool {
        AudioSessionSetup.activate()
        if !engine.isRunning {
            engine.prepare()
            try? engine.start()
        }
        // Starting the player on a stopped engine raises an exception that can't be caught.
        guard engine.isRunning else { return false }
        lock.withLock { wanted = true }
        node.play()
        return true
    }

    func pause() {
        lock.withLock { wanted = false }
        node.pause()
    }

    var isRunning: Bool { engine.isRunning }

    func setVolume(_ v: Float) {
        engine.mainMixerNode.outputVolume = v
    }

    /// Drops everything scheduled and wakes up whoever was waiting for it.
    func stop() {
        node.stop()
        resumePending(false)
    }

    /// Lets the engine go. A paused engine still runs, which keeps the app awake in the background.
    func shutdown() {
        lock.withLock { wanted = false }
        stop()
        engine.stop()
    }

    /// Plays one buffer and returns once it has been heard. Returns false if playback was stopped.
    func play(_ buffer: AVAudioPCMBuffer) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            lock.lock()
            pending?.resume(returning: false)
            pending = cont
            pendingID += 1
            let id = pendingID
            let go = wanted
            lock.unlock()
            node.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
                self?.resumePending(true, id: id)
            }
            if go, !node.isPlaying, engine.isRunning { node.play() }
        }
    }

    private func resumePending(_ value: Bool, id: Int? = nil) {
        lock.lock()
        if let id, id != pendingID {
            lock.unlock()
            return
        }
        let cont = pending
        pending = nil
        lock.unlock()
        cont?.resume(returning: value)
    }

    func silence(_ seconds: Double) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(max(seconds, 0.05) * format.sampleRate)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buf.frameLength = frames
        if let ch = buf.floatChannelData {
            for c in 0..<Int(format.channelCount) {
                ch[c].update(repeating: 0, count: Int(frames))
            }
        }
        return buf
    }

    // MARK: Rendering

    /// Speech for a piece of text: a recorded file when one exists, otherwise the given on-device voice.
    /// `rate` is for the on-device voice. A recording plays at `recordedRate` (1 is the speaker's own pace),
    /// which is `rate` unless the caller says otherwise.
    func render(_ text: String, voice: AVSpeechSynthesisVoice?, lang: SpeechLang, rate: Float, recordedRate: Float? = nil) async -> AVAudioPCMBuffer? {
        // Spaces between Japanese phrases are for reading only; the voice would pause at each one.
        let clean = lang == .ja ? text.replacingOccurrences(of: " ", with: "") : text
        let fileRate = recordedRate ?? rate
        let key = "\(voice?.identifier ?? lang.rawValue)|\(rate)|\(fileRate)|\(clean)"
        if let hit = lock.withLock({ cache[key] }) {
            return hit
        }

        var result: AVAudioPCMBuffer?
        if let url = Bundle.main.url(forResource: Voices.audioKey(clean, lang), withExtension: "mp3") {
            // Off the main thread: decoding and changing the pace take a moment.
            result = await Task.detached(priority: .userInitiated) {
                self.readFile(url, rate: fileRate)
            }.value
            debugLog("recorded \(result == nil ? "failed" : "ok") at \(fileRate): \(clean)")
        }
        if result == nil {
            // Off the main thread: the voice may need it while it starts up.
            result = await Task.detached(priority: .userInitiated) {
                await self.synthesize(clean, voice: voice, lang: lang, rate: rate)
            }.value
        }
        if let result { keep(result, as: key) }
        return result
    }

    /// A recording in the app by its file name, for the lines of an episode: the name says who speaks,
    /// the text alone doesn't. `rate` 1 is the speaker's own pace. Nil when there is no such file.
    func recording(_ name: String, rate: Float = 1) async -> AVAudioPCMBuffer? {
        let key = "file|\(rate)|\(name)"
        if let hit = lock.withLock({ cache[key] }) {
            return hit
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3") else { return nil }
        let result = await Task.detached(priority: .userInitiated) {
            self.readFile(url, rate: rate)
        }.value
        debugLog("line \(result == nil ? "failed" : "ok") at \(rate): \(name)")
        if let result { keep(result, as: key) }
        return result
    }

    private func keep(_ buffer: AVAudioPCMBuffer, as key: String) {
        lock.withLock {
            cache[key] = buffer
            cacheOrder.append(key)
            if cacheOrder.count > 80 {
                cache[cacheOrder.removeFirst()] = nil
            }
        }
    }

    private func readFile(_ url: URL, rate: Float) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buf)) != nil,
              let plain = convert(buf)
        else { return nil }
        // Close enough to the speaker's own pace: leave the recording untouched.
        guard abs(rate - 1) > 0.02 else { return plain }
        return Self.stretch(plain, rate: rate) ?? plain
    }

    /// The same recording slower or faster, at the same pitch. Worked out ahead of time in an engine of its own
    /// that makes no sound, so the engine that plays stays as simple as it is.
    static func stretch(_ buf: AVAudioPCMBuffer, rate: Float) -> AVAudioPCMBuffer? {
        let format = buf.format
        let offline = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let pace = AVAudioUnitTimePitch()
        pace.rate = min(max(rate, 0.5), 2)
        offline.attach(player)
        offline.attach(pace)
        offline.connect(player, to: pace, format: format)
        // Straight to the output: a mixer in between would turn the recording down.
        offline.connect(pace, to: offline.outputNode, format: format)
        do {
            try offline.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
            try offline.start()
        } catch {
            return nil
        }
        defer { offline.stop() }
        player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        player.play()

        // The unit holds the sound back a little, so render that much more and the end isn't cut off.
        let held = AVAudioFrameCount(max(pace.latency, 0) * format.sampleRate) + 2048
        let wanted = AVAudioFrameCount(Double(buf.frameLength) / Double(pace.rate)) + held
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: wanted),
              let chunk = AVAudioPCMBuffer(pcmFormat: offline.manualRenderingFormat, frameCapacity: offline.manualRenderingMaximumFrameCount),
              let to = out.floatChannelData
        else { return nil }
        while out.frameLength < wanted {
            let count = min(chunk.frameCapacity, wanted - out.frameLength)
            guard (try? offline.renderOffline(count, to: chunk)) == .success,
                  chunk.frameLength > 0, let from = chunk.floatChannelData
            else { break }
            for c in 0..<Int(format.channelCount) {
                (to[c] + Int(out.frameLength)).update(from: from[c], count: Int(chunk.frameLength))
            }
            out.frameLength += chunk.frameLength
        }
        return out.frameLength > 0 ? out : nil
    }

    private func synthesize(_ text: String, voice: AVSpeechSynthesisVoice?, lang: SpeechLang, rate: Float) async -> AVAudioPCMBuffer? {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice ?? AVSpeechSynthesisVoice(language: lang.rawValue)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * rate
        // A fresh synthesizer per text, kept alive by the collector until it is done.
        let collector = BufferCollector(synth: AVSpeechSynthesizer())
        debugLog("write start: \(text)")
        let chunks: [AVAudioPCMBuffer] = await withCheckedContinuation { cont in
            collector.onDone = { cont.resume(returning: $0) }
            collector.start(utterance)
        }
        guard let joined = Self.join(chunks) else { return nil }
        return convert(joined)
    }

    /// Glues the voice's small chunks together, so the sample-rate conversion runs once without clicks.
    private static func join(_ chunks: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer? {
        guard let first = chunks.first else { return nil }
        let total = chunks.reduce(0) { $0 + $1.frameLength }
        guard total > 0, let out = AVAudioPCMBuffer(pcmFormat: first.format, frameCapacity: total) else { return nil }
        let bytesPerFrame = Int(first.format.streamDescription.pointee.mBytesPerFrame)
        let outList = UnsafeMutableAudioBufferListPointer(out.mutableAudioBufferList)
        var offset = 0
        for chunk in chunks where chunk.frameLength > 0 {
            let inList = UnsafeMutableAudioBufferListPointer(chunk.mutableAudioBufferList)
            let bytes = Int(chunk.frameLength) * bytesPerFrame
            for i in 0..<min(inList.count, outList.count) {
                guard let src = inList[i].mData, let dst = outList[i].mData else { continue }
                memcpy(dst.advanced(by: offset), src, bytes)
            }
            offset += bytes
        }
        out.frameLength = total
        return out
    }

    private func convert(_ buf: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buf.format == format { return buf }
        guard let converter = AVAudioConverter(from: buf.format, to: format) else { return nil }
        let ratio = format.sampleRate / buf.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buf.frameLength) * ratio) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buf
        }
        return error == nil ? out : nil
    }
}

/// Collects the chunks AVSpeechSynthesizer.write hands over on its own thread.
nonisolated private final class BufferCollector: @unchecked Sendable {
    var onDone: (([AVAudioPCMBuffer]) -> Void)?
    private var synth: AVSpeechSynthesizer?

    init(synth: AVSpeechSynthesizer) {
        self.synth = synth
    }

    func start(_ utterance: AVSpeechUtterance) {
        lastChunk = Date()
        synth?.write(utterance) { [self] buffer in
            add(buffer)
        }
        // Some voices never send the closing empty buffer: stop waiting after a quiet moment.
        armTimeout()
    }
    private var chunks: [AVAudioPCMBuffer] = []
    private var finished = false
    private var lastChunk = Date()
    private let lock = NSLock()

    func add(_ buffer: AVAudioBuffer) {
        lock.lock()
        lastChunk = Date()
        guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else {
            lock.unlock()
            finish()
            return
        }
        chunks.append(pcm)
        lock.unlock()
    }

    func armTimeout() {
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { [self] in
            lock.lock()
            let quiet = Date().timeIntervalSince(lastChunk)
            let done = finished
            lock.unlock()
            if done { return }
            if quiet > 3.0 { finish() } else { armTimeout() }
        }
    }

    private func finish() {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let result = chunks
        let done = onDone
        onDone = nil
        synth = nil
        lock.unlock()
        debugLog("write done: \(result.count) chunks")
        done?(result)
    }
}

nonisolated func debugLog(_ s: String) {
    #if DEBUG
    Logger(subsystem: "kotoba", category: "audio").notice("\(s, privacy: .public)")
    #endif
}
