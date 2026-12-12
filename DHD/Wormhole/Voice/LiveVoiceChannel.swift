import AVFoundation
import os

/// The wormhole's voice: microphone → AAC-ELD packets → the other phone, and back out of the loudspeaker.
///
/// The audio session and engine belong to `VoiceAudio`, off the main thread. Capture runs on the microphone tap's
/// thread (`CapturePipeline`); playback decodes on the main actor every packet duration through a `JitterBuffer` into
/// a ring that an `AVAudioSourceNode` reads on the render thread.
/// Packets are a 2-byte big-endian sequence number followed by the AAC-ELD payload.
@MainActor
final class LiveVoiceChannel: VoiceChannel {
    var isMuted = false {
        didSet { muted.withLock { [isMuted] in $0 = isMuted } }
    }

    private let ring = PCMRing(capacity: Int(AACELDCodec.sampleRate) / 4) // 250 ms of delay at most
    private let muted = OSAllocatedUnfairLock(initialState: false)
    private let audio: VoiceAudio
    private var decoder: AACELDCodec.Decoder?
    private var jitter = JitterBuffer()
    private var playbackTask: Task<Void, Never>?
    private var isRunning = false
    /// Bumped by every `stop()`, so a start still under way can tell it was stopped.
    private var generation = 0

    init() {
        audio = VoiceAudio(ring: ring, muted: muted)
    }

    /// Loads the AAC-ELD codec in the background, ahead of the first call. The first codec made in a launch takes
    /// about 65 ms (later ones about 7 ms), and the decoder is made on the main thread, so the first call stuttered.
    nonisolated static func warmUpCodec() {
        Task.detached(priority: .utility) {
            _ = try? AACELDCodec.Decoder()
            _ = try? AACELDCodec.Encoder()
        }
    }

    func start(sendPacket: @escaping @MainActor (Data) -> Void) async -> VoiceStartResult {
        let generation = generation
        let canRecord = await Self.microphoneAllowed()
        let result: VoiceStartResult = canRecord ? .talkAndListen : .listenOnly
        guard generation == self.generation else { return result }
        let send = UncheckedSendable(value: sendPacket)
        do {
            decoder = try AACELDCodec.Decoder()
            try await audio.start(recording: canRecord) { packet in
                Task { @MainActor in send.value(packet) }
            }
        } catch {
            Log.audio.error("Voice failed to start: \(error.localizedDescription, privacy: .public)")
            stop()
            return result
        }
        // Stopped while the engine was starting: that stop runs on `audio` after the start, and undoes it.
        guard generation == self.generation else { return result }
        isRunning = true
        startPlaybackClock()
        return result
    }

    func receive(_ packet: Data) {
        guard isRunning, packet.count > 2 else { return }
        let sequence = UInt16(packet[packet.startIndex]) << 8 | UInt16(packet[packet.startIndex + 1])
        jitter.push(packet.dropFirst(2), sequence: sequence)
    }

    func stop() {
        generation += 1
        isRunning = false
        playbackTask?.cancel()
        playbackTask = nil
        decoder = nil
        jitter = JitterBuffer()
        ring.clear()
        let audio = audio
        Task { await audio.stop() }
    }

    private static func microphoneAllowed() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: true
        case .undetermined: await AVAudioApplication.requestRecordPermission()
        default: false
        }
    }

    /// Every packet duration, moves the next packet from the jitter buffer to the playback ring. Ticks are on absolute
    /// deadlines, and a late wake-up catches up on the ticks it missed, so playback keeps pace with the sender instead
    /// of drifting behind it.
    private func startPlaybackClock() {
        let interval = Duration.seconds(Double(AACELDCodec.framesPerPacket) / AACELDCodec.sampleRate)
        playbackTask = Task { [weak self] in
            let clock = ContinuousClock()
            var deadline = clock.now
            while !Task.isCancelled {
                deadline += interval
                try? await Task.sleep(until: deadline, clock: clock)
                guard let self, isRunning else { return }
                playNextPacket()
                while deadline + interval <= clock.now {
                    deadline += interval
                    playNextPacket()
                }
            }
        }
    }

    private func playNextPacket() {
        if let packet = jitter.pop(), let pcm = decoder?.decode(packet) {
            ring.write(pcm)
        }
    }
}

/// The voice's audio session and engine. An actor because configuring and starting them blocks for a moment (half a
/// second the first time in a launch, with voice processing), which on the main thread froze the gate's animations.
private actor VoiceAudio {
    private let engine = AVAudioEngine()
    private let ring: PCMRing
    private let muted: OSAllocatedUnfairLock<Bool>
    private var capture: CapturePipeline?
    /// Where captured packets go; `nil` when listening only.
    private var send: (@Sendable (Data) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var isStarted = false

    init(ring: PCMRing, muted: OSAllocatedUnfairLock<Bool>) {
        self.ring = ring
        self.muted = muted
    }

    func start(recording: Bool, send: @escaping @Sendable (Data) -> Void) throws {
        guard !isStarted else { return }
        // Set first, so `stop()` undoes a start that fails part-way.
        isStarted = true
        self.send = recording ? send : nil
        try configureSession(recording: recording)
        setUpPlayback()
        if recording {
            try engine.inputNode.setVoiceProcessingEnabled(true)
            try setUpCapture()
        }
        engine.prepare()
        try engine.start()
        observeSession()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        send = nil
        if capture != nil { engine.inputNode.removeTap(onBus: 0) }
        capture = nil
        engine.stop()
        // Back to the effects session (see SoundPlayer): mixes with other audio and respects the silent switch.
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient)
            try session.setActive(true)
        } catch {
            Log.audio.error("Failed to restore the audio session: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Setup

    private func configureSession(recording: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if recording {
            // Loudspeaker unless headphones or a headset are connected.
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
        } else {
            try session.setCategory(.playback, mode: .spokenAudio)
        }
        try session.setPreferredSampleRate(AACELDCodec.sampleRate)
        try session.setActive(true)
    }

    private func setUpPlayback() {
        let ring = ring
        let source = AVAudioSourceNode(format: AACELDCodec.pcmFormat) { _, _, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let data = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            ring.read(into: data, count: Int(frameCount))
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: AACELDCodec.pcmFormat)
    }

    private func setUpCapture() throws {
        guard let send else { return }
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        let pipeline = try CapturePipeline(inputFormat: inputFormat, muted: muted, send: send)
        capture = pipeline
        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { buffer, _ in
            pipeline.process(buffer)
        }
    }

    /// After a route change (headphones, a Bluetooth headset) the engine stops itself and the input format may change:
    /// rebuild the microphone tap for the new format and restart.
    private func restartAfterConfigurationChange() {
        guard isStarted else { return }
        Log.audio.info("Audio configuration changed; restarting voice")
        do {
            if send != nil {
                if capture != nil { engine.inputNode.removeTap(onBus: 0) }
                capture = nil
                try setUpCapture()
            }
            engine.prepare()
            try engine.start()
        } catch {
            Log.audio.error("Voice failed to restart: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// A phone call or alarm pauses the voice; it resumes afterwards and the wormhole stays open.
    private func interrupted(began: Bool) {
        guard isStarted else { return }
        if began {
            engine.pause()
            return
        }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch {
            Log.audio.error("Voice failed to resume: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// A route change restarts the voice; an interruption pauses it until it's over.
    private func observeSession() {
        observers.append(NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            Task { await self?.restartAfterConfigurationChange() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: nil
        ) { [weak self] notification in
            guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            let began = type == .began
            Task { await self?.interrupted(began: began) }
        })
    }
}

/// Microphone buffers → 16 kHz mono → AAC-ELD → numbered packets. Runs on the tap's thread only. Drops buffers
/// while `muted` (the channel's mute switch) is on.
private final class CapturePipeline: @unchecked Sendable {
    private let resampler: AVAudioConverter
    private let encoder: AACELDCodec.Encoder
    private let send: @Sendable (Data) -> Void
    private let muted: OSAllocatedUnfairLock<Bool>
    private var sequence: UInt16 = 0

    init(inputFormat: AVAudioFormat, muted: OSAllocatedUnfairLock<Bool>,
         send: @escaping @Sendable (Data) -> Void) throws {
        guard let resampler = AVAudioConverter(from: inputFormat, to: AACELDCodec.pcmFormat) else {
            throw AACELDCodec.CodecError.unavailable
        }
        self.resampler = resampler
        encoder = try AACELDCodec.Encoder()
        self.muted = muted
        self.send = send
    }

    func process(_ buffer: AVAudioPCMBuffer) {
        guard !muted.withLock({ $0 }), let mono = resample(buffer) else { return }
        for payload in encoder.encode(mono) {
            var packet = Data([UInt8(sequence >> 8), UInt8(sequence & 0xFF)])
            packet.append(payload)
            sequence &+= 1
            send(packet)
        }
    }

    private func resample(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let ratio = AACELDCodec.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: AACELDCodec.pcmFormat, frameCapacity: capacity) else { return nil }
        var supplied = false
        var error: NSError?
        let status = resampler.convert(to: output, error: &error) { _, inputStatus in
            if supplied {
                inputStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            inputStatus.pointee = .haveData
            return buffer
        }
        return status == .error ? nil : output
    }
}

/// Decoded samples waiting to be played. Written on the main actor, read on the render thread; on overflow the oldest
/// samples are dropped, so delay can't build up, and an empty ring plays silence.
private final class PCMRing: @unchecked Sendable {
    private let capacity: Int
    private let samples = OSAllocatedUnfairLock(initialState: [Float]())

    init(capacity: Int) {
        self.capacity = capacity
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let incoming = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        samples.withLock { samples in
            samples.append(contentsOf: incoming)
            if samples.count > capacity { samples.removeFirst(samples.count - capacity) }
        }
    }

    func read(into destination: UnsafeMutablePointer<Float>, count: Int) {
        // Unchecked: the render thread's buffer pointer only lives for this call.
        samples.withLockUnchecked { samples in
            let available = min(count, samples.count)
            if available > 0 {
                samples.withUnsafeBufferPointer { destination.update(from: $0.baseAddress!, count: available) }
                samples.removeFirst(available)
            }
            if available < count { (destination + available).initialize(repeating: 0, count: count - available) }
        }
    }

    func clear() {
        samples.withLock { $0.removeAll() }
    }
}
