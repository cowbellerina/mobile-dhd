import AVFoundation
import SwiftUI

/// The kawoosh, rendered in Blender (scripts/render_kawoosh.sh): `Kawoosh.mov`, HEVC with alpha. Size it
/// `Kawoosh.reach` lip diameters wide, centred on the gate: the render frames that square.
///
/// The player lives as long as the gate, loaded and paused on the first frame, so a kawoosh starts the moment it's
/// asked for. A player made for each kawoosh took a few hundred milliseconds to show its first frame (the first time in
/// a launch, twice as long as later), so the plume came in well after its sound.
struct KawooshView: UIViewRepresentable {
    /// The kawoosh to play: a new value plays it from the start; nil hides it, ready for the next.
    let playing: Int?

    func makeUIView(context: Context) -> KawooshPlayerView {
        KawooshPlayerView()
    }

    func updateUIView(_ view: KawooshPlayerView, context: Context) {
        view.show(playing)
    }
}

final class KawooshPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer } // swiftlint:disable:this force_cast
    private let player = AVPlayer()
    private var current: Int?
    private var status: NSKeyValueObservation?

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        setHidden(true)
        guard let url = Bundle.main.url(forResource: "Kawoosh", withExtension: "mov") else {
            Log.wormhole.error("Kawoosh.mov is missing from the app bundle")
            return
        }
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.isMuted = true // the kawoosh sound plays separately, with the haptic
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.automaticallyWaitsToMinimizeStalling = false // a local file: start at once
        player.actionAtItemEnd = .pause
        playerLayer.player = player
        // Keeps the video's alpha: without a BGRA buffer the layer draws the transparent parts black.
        playerLayer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        playerLayer.videoGravity = .resizeAspect
        status = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .readyToPlay else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.rewind() } }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ kawoosh: Int?) {
        guard kawoosh != current else { return }
        current = kawoosh
        if kawoosh != nil {
            setHidden(false)
            player.play()
        } else {
            player.pause()
            setHidden(true)
            rewind()
        }
    }

    /// Back to the first frame, decoded and ready, unless a kawoosh is playing.
    private func rewind() {
        guard current == nil, player.currentItem?.status == .readyToPlay else { return }
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            guard finished else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.current == nil, self.player.rate == 0 else { return }
                    self.player.preroll(atRate: 1)
                }
            }
        }
    }

    private func setHidden(_ hidden: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.isHidden = hidden
        CATransaction.commit()
    }
}
