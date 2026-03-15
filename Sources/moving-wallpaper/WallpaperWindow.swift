import AppKit
import CoreGraphics

final class WallpaperWindow: NSWindow {

    init(screen: NSScreen) {
        // Use the designated initializer (no screen: param — that overload is a convenience init).
        // We set the frame explicitly after construction.
        super.init(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        // Place below Finder desktop icons, above the static wallpaper.
        // CGWindowLevelForKey(.desktopWindow) is the documented stable API for this.
        let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
        self.level = NSWindow.Level(rawValue: desktopLevel)

        // Stay on all Spaces, remain stationary in Mission Control,
        // stay visible when another app goes full-screen.
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary
        ]

        self.styleMask = .borderless
        // Clear + non-opaque so no black flash appears before the first video frame.
        self.backgroundColor = .clear
        self.isOpaque = false
        self.ignoresMouseEvents = true
        self.setFrame(screen.frame, display: false)
        self.makeKeyAndOrderFront(nil)
    }
}
