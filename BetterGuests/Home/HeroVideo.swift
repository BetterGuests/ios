import AVFoundation
import SwiftUI

struct HeroVideo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion, let url = Bundle.main.url(forResource: "hero-loop", withExtension: "mp4") {
            GeometryReader { proxy in
                LoopingVideo(url: url, isOnScreen: proxy.frame(in: .global).maxY > 0)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct LoopingVideo: UIViewRepresentable {
    let url: URL
    let isOnScreen: Bool

    func makeUIView(context: Context) -> LoopingVideoView {
        LoopingVideoView(url: url)
    }

    func updateUIView(_ view: LoopingVideoView, context: Context) {
        view.isOnScreen = isOnScreen
    }
}

private final class LoopingVideoView: UIView {
    private static let rate: Float = 0.8

    private let player = AVQueuePlayer()
    private let looper: AVPlayerLooper

    var isOnScreen = true {
        didSet {
            if oldValue != isOnScreen { syncPlayback() }
        }
    }

    override static var layerClass: AnyClass { AVPlayerLayer.self }

    init(url: URL) {
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        super.init(frame: .zero)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.defaultRate = Self.rate
        if let layer = layer as? AVPlayerLayer {
            layer.player = player
            layer.videoGravity = .resizeAspectFill
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncPlayback),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        syncPlayback()
    }

    @objc private func syncPlayback() {
        if window != nil, isOnScreen {
            player.play()
        } else {
            player.pause()
        }
    }
}
