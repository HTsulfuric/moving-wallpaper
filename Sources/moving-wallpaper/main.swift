import AppKit

NSApp = NSApplication.shared
NSApp.setActivationPolicy(.accessory)

let config = loadConfig()

let screens = NSScreen.screens
guard !screens.isEmpty else {
    fputs("moving-wallpaper: no displays found\n", stderr)
    exit(1)
}

// Try each display entry; skip on sync validation failures, exit(1) if none succeed.
var windows: [WallpaperWindow] = []
var players: [AnyObject] = []

for entry in config.displays {
    guard entry.display < screens.count else {
        fputs("moving-wallpaper: display \(entry.display) not connected, skipping\n", stderr)
        continue
    }

    let path = (entry.path as NSString).expandingTildeInPath
    guard FileManager.default.fileExists(atPath: path) else {
        fputs("moving-wallpaper: path not found at \(path), skipping display \(entry.display)\n", stderr)
        continue
    }

    guard let mediaType = MediaType(path: path) else {
        fputs("moving-wallpaper: unrecognized file type for \(path), skipping display \(entry.display)\n", stderr)
        continue
    }

    let screen = screens[entry.display]
    let window = WallpaperWindow(screen: screen)

    guard let contentView = window.contentView else {
        fputs("moving-wallpaper: window has no content view for display \(entry.display), skipping\n", stderr)
        continue
    }

    switch mediaType {
    case .video:
        let player = VideoPlayer()
        player.attach(to: contentView, videoURL: URL(fileURLWithPath: path))
        players.append(player)
    case .image:
        let renderer = ImageRenderer()
        renderer.attach(to: contentView, imageURL: URL(fileURLWithPath: path))
        players.append(renderer)
    }

    windows.append(window)
}

guard !windows.isEmpty else {
    fputs("moving-wallpaper: no displays could be configured\n", stderr)
    exit(1)
}

NSApp.run()
