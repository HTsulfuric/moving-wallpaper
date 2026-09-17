import AVFoundation
import AppKit

// @unchecked Sendable: all state is only touched on the main thread — KVO callbacks
// hop to main before reading or writing anything.
final class VideoPlayer: @unchecked Sendable {
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private var observations: [NSKeyValueObservation] = []
    private var videoURL: URL?
    private var restartCount = 0

    // AVPlayerLooper reports failure through its status; if it fails this many times
    // without completing a loop in between, stop retrying so a broken file can't hot-loop.
    private static let maxRestarts = 5

    func attach(to view: NSView, videoURL: URL) {
        self.videoURL = videoURL

        // resizeAspectFill fills the display, cropping edges proportionally
        // if the video aspect ratio doesn't match the screen.
        let layer = AVPlayerLayer()
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.wantsLayer = true
        view.layer?.addSublayer(layer)
        // Retained for potential resize on display changes.
        self.playerLayer = layer

        Task { @MainActor in
            await self.startPlayback()
        }
    }

    @MainActor
    private func startPlayback() async {
        guard let videoURL else { return }

        // Build a video-only asset. If the file carries an audio track, AVPlayer drives
        // an audio queue for it even when muted; on system sleep/wake that queue can fail
        // to start (kAudioQueueErr_CannotStart, -66681), which fails the AVPlayerLooper,
        // empties the queue, and leaves the layer blank. Stripping audio removes the
        // dependency on the audio device entirely.
        let asset: AVAsset
        do {
            asset = try await Self.videoOnlyAsset(from: videoURL)
        } catch {
            fputs("moving-wallpaper: failed to load video — \(error.localizedDescription)\n", stderr)
            exit(1)
        }

        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true
        self.player = queuePlayer

        // AVPlayerLooper manages the queue internally — do NOT insert the template
        // item manually. The looper creates its own copies for seamless looping.
        let templateItem = AVPlayerItem(asset: asset)
        let looper = AVPlayerLooper(player: queuePlayer, templateItem: templateItem)
        self.looper = looper

        observations = []

        // Template item load failure is fatal (bad file).
        observations.append(templateItem.observe(\.status, options: [.new]) { item, _ in
            // Fires on an AVFoundation thread; exit(1) is safe from anywhere.
            if item.status == .failed {
                let err = item.error?.localizedDescription ?? "unknown error"
                fputs("moving-wallpaper: failed to load video — \(err)\n", stderr)
                exit(1)
            }
        })

        // Looper failure at runtime is recoverable: log it and rebuild the player.
        observations.append(looper.observe(\.status, options: [.new]) { [weak self] looper, _ in
            guard looper.status == .failed else { return }
            let err = looper.error.map { String(describing: $0) } ?? "unknown error"
            let loops = looper.loopCount
            DispatchQueue.main.async {
                fputs("moving-wallpaper: player looper failed after \(loops) loops — \(err)\n", stderr)
                self?.restart()
            }
        })

        // A completed loop means playback is healthy again — reset the retry budget.
        observations.append(looper.observe(\.loopCount, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.restartCount = 0 }
        })

        playerLayer?.player = queuePlayer
        queuePlayer.play()
        fputs("moving-wallpaper: playing \(videoURL.lastPathComponent)\n", stderr)
    }

    @MainActor
    private func restart() {
        restartCount += 1
        guard restartCount <= Self.maxRestarts else {
            fputs("moving-wallpaper: giving up after \(Self.maxRestarts) restarts\n", stderr)
            return
        }
        player?.pause()
        looper?.disableLooping()
        // Brief delay so a transient condition (e.g. wake-from-sleep) has settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            Task { @MainActor in
                await self?.startPlayback()
            }
        }
    }

    /// Returns a composition containing only the video track of the file.
    private static func videoOnlyAsset(from url: URL) async throws -> AVAsset {
        let source = AVURLAsset(url: url)
        let (tracks, duration) = try await source.load(.tracks, .duration)
        guard let videoTrack = tracks.first(where: { $0.mediaType == .video }) else {
            throw NSError(domain: "moving-wallpaper", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no video track in \(url.path)"])
        }
        let composition = AVMutableComposition()
        guard let target = composition.addMutableTrack(withMediaType: .video,
                                                       preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw NSError(domain: "moving-wallpaper", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "could not create composition track"])
        }
        try target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)
        target.preferredTransform = try await videoTrack.load(.preferredTransform)
        return composition
    }
}
