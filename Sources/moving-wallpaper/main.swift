import AppKit

NSApp = NSApplication.shared
NSApp.setActivationPolicy(.accessory)

let config = loadConfig()

// Resolve target display — fall back to primary if index is out of range.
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

NSApp.run()
