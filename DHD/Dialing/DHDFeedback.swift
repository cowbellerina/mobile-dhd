import AVFoundation

/// Sound feedback for DHD events. Replaces the Expo app's `useDHDSounds`. Haptics are `.sensoryFeedback` in the views
/// (`DHDScreen`), driven by the view model's state.
@MainActor
protocol DHDFeedback: AnyObject {
    func glyphEncoded()
    func wormholeEstablished()
    func dialFailed()
    func wormholeShutdown()
}

/// The sound files in DHD/Resources/Sounds, written by scripts/import_sounds.sh.
enum DHDSound: String, CaseIterable {
    case glyphHit = "SG-1-Glyph-Hit-1"
    case kawoosh = "Kawoosh-1"
    case dialAbort = "SG-1-Dial-Abort"
    case chevronLock = "Gate-Chevron-Lock"
    case wormholeShutdown = "Wormhole-Shutdown"
    case irisClose = "Iris-Close"
    case irisOpen = "Iris-Open"

    /// UI tests set `DHD_MUTE_SOUNDS=1` so a test run stays silent; the app never sets it.
    static func areMuted(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        environment["DHD_MUTE_SOUNDS"] == "1"
    }
}

@MainActor
final class LiveDHDFeedback: DHDFeedback {
    /// `nil` when sounds are muted (UI tests): nothing is loaded or played, and the audio session is left alone.
    private let sounds: SoundPlayer? = DHDSound.areMuted() ? nil : SoundPlayer()

    init() {
        guard let sounds else { return }
        Task { await sounds.load() }
    }

    func glyphEncoded() {
        play(.glyphHit)
    }

    func wormholeEstablished() {
        play(.kawoosh)
    }

    func dialFailed() {
        play(.dialAbort)
    }

    func wormholeShutdown() {
        play(.wormholeShutdown)
    }

    private func play(_ sound: DHDSound) {
        guard let sounds else { return }
        Task { await sounds.play(sound) }
    }
}

extension LiveDHDFeedback: GateFeedback {
    func chevronLocked() {
        play(.chevronLock)
    }

    func dialBlocked() {
        play(.dialAbort)
    }

    func irisClosed() {
        play(.irisClose)
    }

    func irisOpened() {
        play(.irisOpen)
    }
}

/// Owns the audio session and players. An actor so their setup and playback, which can block (iOS flags it as a
/// hang risk on the main thread), run off the main thread.
private actor SoundPlayer {
    private var players: [DHDSound: AVAudioPlayer] = [:]

    func load() {
        do {
            // Ambient: mixes with other audio and respects the silent switch, like expo-audio's default.
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient)
            try session.setActive(true)
        } catch {
            Log.audio.error("Failed to activate audio session: \(error.localizedDescription, privacy: .public)")
        }

        for sound in DHDSound.allCases {
            guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav") else {
                Log.audio.error("Missing sound \(sound.rawValue, privacy: .public)")
                continue
            }
            do {
                let player = try AVAudioPlayer(contentsOf: url)
                player.prepareToPlay()
                players[sound] = player
            } catch {
                Log.audio.error("Failed to load \(sound.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        // On a device the first sound in a launch starts the audio output, which takes a moment, so the first
        // glyph hit came late. Play one silently now to get that out of the way.
        if let player = players[.glyphHit] {
            player.volume = 0
            player.play()
        }
    }

    /// Restarts the sound if it's already playing, so rapid taps each get a hit.
    func play(_ sound: DHDSound) {
        guard let player = players[sound] else { return }
        player.volume = 1 // after the silent warm-up in load()
        player.currentTime = 0
        player.play()
    }
}
