import AVFoundation
import AppKit

final class VideoPlayer {
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private var observation: NSKeyValueObservation?

    func attach(to view: NSView, videoURL: URL) {
        let item = AVPlayerItem(url: videoURL)
        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true

        // Observe item status — AVPlayerLooper requires .readyToPlay.
        // Without this check, the looper silently fails on corrupt or
        // unsupported files and shows nothing.
        observation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            switch observedItem.status {
            case .readyToPlay:
                self?.looper = AVPlayerLooper(player: queuePlayer, templateItem: observedItem)
                queuePlayer.play()
            case .failed:
                let err = observedItem.error?.localizedDescription ?? "unknown error"
                fputs("moving-wallpaper: failed to load video — \(err)\n", stderr)
                exit(1)
            default:
                break
            }
        }

        // resizeAspectFill fills the display, cropping edges proportionally
        // if the video aspect ratio doesn't match the screen.
        let layer = AVPlayerLayer(player: queuePlayer)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.wantsLayer = true
        view.layer?.addSublayer(layer)

        self.player = queuePlayer
        self.playerLayer = layer

        // Insert the item to start loading
        queuePlayer.insert(item, after: nil)
    }
}
