import AVFoundation
import SwiftUI

/// Plays the gate's effects once, out of sight, when the gate screen first appears, so the first real wormhole and
/// iris run as smoothly as later ones. (The kawoosh's own player is always loaded and ready; see `KawooshView`.)
///
/// The first time in a launch that a video with alpha plays, iOS sets up its decoder and the video drops frames; the
/// pool's shaders are compiled the first time they draw, which stalls the kawoosh. Every later play is smooth. So this
/// plays the iris videos (muted) and draws both shaders, all at a few points across and nearly transparent
/// (SwiftUI and Core Animation skip drawing fully transparent views), then removes itself. Once per launch.
struct GateWarmUp: View {
    @MainActor private static var isDone = false
    @State private var isShowing = false

    var body: some View {
        ZStack {
            if isShowing {
                ZStack {
                    WarmUpVideos()
                    EventHorizonView()
                    GateLightView(lip: 0.7)
                }
                .frame(width: 4, height: 4)
                .opacity(0.01)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard !Self.isDone else { return }
            Self.isDone = true
            isShowing = true
            // Long enough for the longer iris video to play through.
            try? await Task.sleep(for: .seconds(max(Iris.closeDuration, Iris.openDuration) + 0.5))
            isShowing = false
        }
    }
}

private struct WarmUpVideos: UIViewRepresentable {
    func makeUIView(context: Context) -> WarmUpVideosView { WarmUpVideosView() }
    func updateUIView(_ view: WarmUpVideosView, context: Context) {}
}

final class WarmUpVideosView: UIView {
    private var players: [AVPlayer] = []

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        for name in ["IrisClose", "IrisOpen"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "mov") else { continue }
            let player = AVPlayer(url: url)
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            let layer = AVPlayerLayer(player: player)
            // The same pixel format as the real players, so the same decoder warms up.
            layer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            self.layer.addSublayer(layer)
            players.append(player)
            player.play()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        for sublayer in layer.sublayers ?? [] { sublayer.frame = bounds }
    }
}
