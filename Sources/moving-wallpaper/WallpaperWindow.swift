import AppKit
import CoreGraphics

final class WallpaperWindow: NSWindow {

    init(screen: NSScreen) {
        // Use the designated initializer (the screen: overload is a convenience init).
        // NSRect.zero here is intentional — setFrame() below owns the final position.
        super.init(
            contentRect: .zero,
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

        // Clear + non-opaque so no black flash appears before the first video frame.
        self.backgroundColor = .clear
        self.isOpaque = false
        self.ignoresMouseEvents = true

        // Cover the full display (including menu bar and dock area) — intentionally
        // using frame, not visibleFrame, so the video fills the entire screen.
        self.setFrame(screen.frame, display: false)

        // orderFront (not makeKeyAndOrderFront) — this window should never steal
        // keyboard focus from the user.
        self.orderFront(nil)
    }
}
