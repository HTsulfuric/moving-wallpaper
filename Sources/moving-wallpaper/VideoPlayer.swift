import AVFoundation
import AppKit

final class VideoPlayer {
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private var observation: NSKeyValueObservation?

    func attach(to view: NSView, videoURL: URL) {
        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true

        // Store before registering KVO so the closure only needs [weak self],
        // avoiding a strong capture of the local `queuePlayer`.
        self.player = queuePlayer

        // AVPlayerLooper manages the queue internally — do NOT insert the template
        // item manually. The looper creates its own copies for seamless looping.
        let templateItem = AVPlayerItem(url: videoURL)
        self.looper = AVPlayerLooper(player: queuePlayer, templateItem: templateItem)

        // Observe the template item for load failure. Dispatched to main thread
        // for safety (AVFoundation fires KVO on internal threads).
        observation = templateItem.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard self != nil else { return }
                if item.status == .failed {
                    let err = item.error?.localizedDescription ?? "unknown error"
                    fputs("moving-wallpaper: failed to load video — \(err)\n", stderr)
                    exit(1)
                }
            }
        }

        // resizeAspectFill fills the display, cropping edges proportionally
        // if the video aspect ratio doesn't match the screen.
        let layer = AVPlayerLayer(player: queuePlayer)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.wantsLayer = true
        view.layer?.addSublayer(layer)
        // Retained for potential resize on display changes.
        self.playerLayer = layer

        queuePlayer.play()
    }
}
