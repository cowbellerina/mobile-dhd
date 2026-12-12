import AVFoundation
import SwiftUI

/// The iris's motion: the blades move for as long as the show's iris sounds play (Iris-Close.wav and Iris-Open.wav,
/// from scripts/import_sounds.sh), and the renders (scripts/render_iris.sh) last as long.
enum Iris {
    static let closeDuration: TimeInterval = 3.38
    static let openDuration: TimeInterval = 3.57

    /// How the pool's light comes and goes as the blades move: in step with the area they uncover, which grows as
    /// the square of how far open they are (eased in and out, like the renders). So opening, the light holds back
    /// until the blades are well apart; closing, it fades long before they seal.
    static func lightAnimation(closing: Bool) -> Animation {
        closing ? .timingCurve(0.4, 0.2, 0.3, 1, duration: closeDuration)
            : .timingCurve(0.7, 0, 0.6, 0.8, duration: openDuration)
    }
}

/// The iris, rendered in Blender from the "Stargate Iris Model" by erickjohnp (scripts/render_iris.sh): `IrisClose.mov`
/// plays as it closes and `IrisOpen.mov` as it opens (both HEVC with alpha). Size it to the lip: the renders frame the
/// lip's circle.
///
/// At rest it's a plain image, the sealed iris (`IrisClosed`, the close video's last frame), or nothing while open; the
/// video player is only on screen while the blades move. With Reduce Motion the sealed iris fades in and out instead.
struct IrisView: View {
    let isClosed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the blades last came to rest.
    @State private var restingClosed: Bool
    @State private var isMoving = false

    init(isClosed: Bool) {
        self.isClosed = isClosed
        _restingClosed = State(initialValue: isClosed)
    }

    var body: some View {
        ZStack {
            if reduceMotion {
                sealed
                    .opacity(isClosed ? 1 : 0)
                    .animation(.easeInOut(duration: 0.3), value: isClosed)
            } else if isMoving {
                IrisPlayer(from: restingClosed, isClosed: isClosed) { closed in
                    restingClosed = closed
                    isMoving = false
                }
            } else if restingClosed {
                sealed
            }
        }
        .accessibilityHidden(true)
        // The gate animates its own changes when the iris does; the still and the player must swap outright, not
        // cross-fade (the Reduce Motion fade above sets its own animation).
        .transaction { $0.animation = nil }
        .onChange(of: isClosed) {
            if reduceMotion { restingClosed = isClosed } else { isMoving = true }
        }
    }

    private var sealed: some View {
        Image("IrisClosed").resizable()
    }
}

private struct IrisPlayer: UIViewRepresentable {
    /// Where the blades start (`IrisView`'s resting state) and where they're headed.
    let from: Bool
    let isClosed: Bool
    let onRest: (Bool) -> Void

    func makeUIView(context: Context) -> IrisPlayerView {
        IrisPlayerView(isClosed: from)
    }

    func updateUIView(_ view: IrisPlayerView, context: Context) {
        view.onRest = onRest
        view.set(closed: isClosed)
    }
}

/// Plays the iris's close or open video when it changes state, and reports when the blades come to rest. Sealed, the
/// still `IrisClosed` shows. Each video has a player of its own. A change mid-way starts the other video from the
/// matching point, so the blades turn back from where they are. A video only shows once it has drawn its first frames
/// from that point: until then the one it replaces stays up, paused (or the still, the same picture), so nothing
/// flashes while it seeks and starts.
final class IrisPlayerView: UIView {
    var onRest: ((Bool) -> Void)?
    private let sealed = UIImageView(image: UIImage(named: "IrisClosed"))
    private let closing = IrisVideo("IrisClose")
    private let opening = IrisVideo("IrisOpen")
    private var isClosed: Bool
    private var observer: NSObjectProtocol?

    init(isClosed: Bool) {
        self.isClosed = isClosed
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        for video in [closing, opening] {
            video.layer.isHidden = true
            layer.addSublayer(video.layer)
        }
        sealed.contentMode = .scaleAspectFit
        sealed.isHidden = !isClosed
        addSubview(sealed)
        observer = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                                          object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated { self?.finished(notification.object as? AVPlayerItem) }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        sealed.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for video in [closing, opening] { video.layer.frame = bounds }
        CATransaction.commit()
    }

    func set(closed: Bool) {
        guard closed != isClosed else {
            // Already there (it changed back before the player came up): nothing to play, so it's at rest.
            if !closing.isPlaying && !opening.isPlaying {
                DispatchQueue.main.async { [weak self] in self?.onRest?(closed) }
            }
            return
        }
        isClosed = closed
        let (next, other) = closed ? (closing, opening) : (opening, closing)
        // How far the blades are toward sealed now, 0…1, to pick up from there.
        let sealedness = other.isPlaying ? (closed ? 1 - other.progress : other.progress) : (closed ? 0 : 1)
        other.stop()
        let start = closed ? sealedness : 1 - sealedness
        next.play(from: start)
        next.whenPast(start * next.duration + 0.05) { [weak self] in
            guard let self else { return }
            setHidden(next, false)
            setHidden(other, true)
            sealed.isHidden = true
        }
    }

    private func finished(_ item: AVPlayerItem?) {
        guard let item, item === closing.item || item === opening.item else { return }
        let done = item === closing.item ? closing : opening
        if done === closing { sealed.isHidden = false }
        for video in [closing, opening] {
            video.stop()
            setHidden(video, true)
        }
        onRest?(done === closing)
    }

    private func setHidden(_ video: IrisVideo, _ hidden: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        video.layer.isHidden = hidden
        CATransaction.commit()
    }
}

/// One of the iris's videos, in a layer of its own with its own player.
private final class IrisVideo {
    let layer = AVPlayerLayer()
    let item: AVPlayerItem?
    private let player = AVPlayer()
    private(set) var isPlaying = false
    private var boundary: Any?

    init(_ name: String) {
        if let url = Bundle.main.url(forResource: name, withExtension: "mov") {
            item = AVPlayerItem(url: url)
        } else {
            item = nil
            Log.wormhole.error("\(name, privacy: .public).mov is missing from the app bundle")
        }
        player.replaceCurrentItem(with: item)
        player.isMuted = true // the iris sounds play separately
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.actionAtItemEnd = .pause
        layer.player = player
        // Keeps the video's alpha: without a BGRA buffer the layer draws the transparent parts black.
        layer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        layer.videoGravity = .resizeAspect
    }

    /// Its length in seconds.
    var duration: Double {
        item?.asset.duration.seconds ?? 0
    }

    /// How far through the video it is, 0…1.
    var progress: Double {
        guard let item, item.duration.seconds > 0 else { return 1 }
        return min(max(item.currentTime().seconds / item.duration.seconds, 0), 1)
    }

    func play(from fraction: Double) {
        guard item != nil else { return }
        player.seek(to: CMTime(seconds: fraction * duration, preferredTimescale: 600), toleranceBefore: .zero,
                    toleranceAfter: .zero)
        player.play()
        isPlaying = true
    }

    func stop() {
        player.pause()
        isPlaying = false
        if let boundary { player.removeTimeObserver(boundary) }
        boundary = nil
    }

    /// Calls `action` once playback passes `seconds`.
    func whenPast(_ seconds: Double, _ action: @escaping @MainActor () -> Void) {
        if let boundary { player.removeTimeObserver(boundary) }
        boundary = player.addBoundaryTimeObserver(forTimes: [NSValue(time: CMTime(seconds: seconds,
                                                                                  preferredTimescale: 600))],
                                                  queue: .main) { MainActor.assumeIsolated { action() } }
    }
}

#Preview {
    struct Demo: View {
        @State private var closed = false
        var body: some View {
            IrisView(isClosed: closed)
                .frame(width: 300, height: 300)
                .background(Circle().fill(.blue))
                .onTapGesture { closed.toggle() }
        }
    }
    return Demo()
}
