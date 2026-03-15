import AppKit

NSApp = NSApplication.shared
NSApp.setActivationPolicy(.accessory)

let config = loadConfig()

let screens = NSScreen.screens
guard !screens.isEmpty else {
    fputs("moving-wallpaper: no displays found\n", stderr)
    exit(1)
}
let screen: NSScreen
if config.display < screens.count {
    screen = screens[config.display]
} else {
    fputs("moving-wallpaper: display index \(config.display) out of range, using primary display\n", stderr)
    screen = screens[0]
}

let window = WallpaperWindow(screen: screen)

let videoPath = (config.video as NSString).expandingTildeInPath
let videoURL = URL(fileURLWithPath: videoPath)

guard FileManager.default.fileExists(atPath: videoPath) else {
    fputs("moving-wallpaper: video file not found at \(videoPath)\n", stderr)
    exit(1)
}

guard let contentView = window.contentView else {
    fputs("moving-wallpaper: window has no content view\n", stderr)
    exit(1)
}

// Stored at top level to keep VideoPlayer alive for the duration of the run loop.
var player: VideoPlayer? = VideoPlayer()
player?.attach(to: contentView, videoURL: videoURL)

NSApp.run()
