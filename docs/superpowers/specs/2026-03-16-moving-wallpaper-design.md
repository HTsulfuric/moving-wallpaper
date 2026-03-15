# Moving Wallpaper — Design Spec

**Date:** 2026-03-16
**Platform:** macOS 14+ (Sonoma / Sequoia / Tahoe)
**Language:** Swift
**Build system:** Swift Package Manager

---

## Overview

A macOS launch agent that plays a user-specified MP4 file as a seamlessly looping video wallpaper on a chosen display. No UI. Configured via a JSON file. Starts automatically on login via launchd.

---

## Requirements

- Play an MP4 video as the desktop wallpaper on a specified display
- Seamless looping (no visible gap or flash at loop point)
- Video plays muted (no audio)
- Runs as a launchd launch agent — starts on login, restarts on crash
- Configured via `~/.config/moving-wallpaper/config.json`
- Targets one display (user specifies index)
- No dock icon, no menu bar icon, no UI

---

## Approach

**Desktop-level NSWindow + AVFoundation**

Creates a borderless `NSWindow` at desktop level — below desktop icons, above the static wallpaper — covering the full bounds of the target display. An `AVPlayerLayer` renders the video into this window using `AVQueuePlayer` + `AVPlayerLooper` for seamless looping.

This is the proven approach used by commercial macOS live wallpaper apps. `WallpaperKit` was considered but does not support arbitrary MP4 playback without a full wallpaper extension, which adds significant complexity with no benefit.

---

## Architecture

### Components

#### `main.swift`
Entry point. Reads config, resolves the target display, creates `WallpaperWindow` and `VideoPlayer`, then starts the `NSApplication` run loop.

Sets `NSApp.setActivationPolicy(.accessory)` to suppress the dock icon while keeping the app functional as a background process. (`.prohibited` is deprecated and broken on macOS 14+; `.accessory` is the correct value for a no-UI background agent.)

#### `Config.swift`
Reads and parses `~/.config/moving-wallpaper/config.json`. Expands `~` in the video path. Exits with a clear error message if the file is missing or malformed.

Config schema:
```json
{
  "video": "/Users/username/Videos/loop.mp4",
  "display": 0
}
```

- `video` — absolute path to the MP4 file (tilde expansion supported)
- `display` — zero-based index into `NSScreen.screens` (0 = primary display). If the index is out of range, falls back to index 0 and logs a warning to stderr.

#### `WallpaperWindow.swift`
Subclass of `NSWindow`. On init:
- Sets `level` using the documented CGWindowLevel API: `NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))`. This places the window below Finder's desktop icons. Do not use `.desktopIconLevel` — it is not a public stable API symbol.
- Sets `collectionBehavior` to `[.canJoinAllSpaces, .stationary, .ignoresApplicationPresentationContext, .fullScreenAuxiliary]` — stays in place across Space switches, does not appear in Mission Control's window list, and remains visible when another app enters full-screen mode.
- `styleMask = .borderless`, `backgroundColor = .clear`, `isOpaque = false`
- Covers the full `frame` of the target `NSScreen`
- `ignoresMouseEvents = true` — clicks pass through to desktop

#### `VideoPlayer.swift`
Manages AVFoundation playback:
- Creates `AVPlayerItem` from the video URL
- Observes `AVPlayerItem.status` using KVO. If status becomes `.failed`, log the error to stderr and exit 1. Do not proceed to create the looper until status is `.readyToPlay`.
- Creates `AVQueuePlayer` with that item. Sets `player.isMuted = true` to suppress audio.
- Creates `AVPlayerLooper` linking the looper to the queue player — this is what produces seamless looping. `AVPlayerLooper` requires the item to have a finite, determined duration; the status check above ensures this.
- Creates `AVPlayerLayer`, sized to fill the window's content view
- `videoGravity = .resizeAspectFill` — fills the frame, cropping edges proportionally if the video aspect ratio doesn't match the display. This is preferred over `.resize` (which stretches) or `.resizeAspect` (which letterboxes).
- Calls `player.play()` to start

### File Structure

```
moving-wallpaper/
├── Package.swift
└── Sources/
    └── moving-wallpaper/
        ├── main.swift
        ├── Config.swift
        ├── WallpaperWindow.swift
        └── VideoPlayer.swift

~/.config/moving-wallpaper/
└── config.json

~/Library/LaunchAgents/
└── com.moving-wallpaper.plist
```

### `Package.swift` Contents

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "moving-wallpaper",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "moving-wallpaper",
            path: "Sources/moving-wallpaper"
        )
    ]
)
```

No additional library targets are needed — `AVFoundation` and `AppKit` are implicitly available on macOS.

---

## Launch Agent

`com.moving-wallpaper.plist` registered with launchd. Includes `StandardErrorPath` so that error output from the process is written to a readable log file (without this, stderr goes nowhere observable):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.moving-wallpaper</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/local/bin/moving-wallpaper</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardErrorPath</key>
  <string>/Users/username/Library/Logs/moving-wallpaper.log</string>
</dict>
</plist>
```

> **Note:** launchd does not expand `~` in plist values. Replace `username` in `StandardErrorPath` with your actual macOS username. The log file will be created automatically.

`KeepAlive = true` means launchd restarts the process if it exits. This also naturally prevents duplicate instances — only one instance runs at a time under launchd.

---

## Error Handling

- Missing config file → print error to stderr, exit 1
- Malformed JSON → print error to stderr, exit 1
- Invalid display index → fall back to primary display (index 0), log warning to stderr
- Missing or unreadable video file → print error to stderr, exit 1
- `AVPlayerItem` fails to load (corrupt file, unsupported codec, live stream) → log error to stderr, exit 1
- All errors written to stderr → captured in `~/Library/Logs/moving-wallpaper.log` via `StandardErrorPath` (must use literal expanded path in plist)

---

## Out of Scope

- Multiple simultaneous displays
- UI for picking the video
- Support for formats other than MP4
- macOS 13 or earlier
- Handling runtime display disconnection (undefined behavior; launchd will restart the agent)
- Guard against multiple simultaneous instances (handled implicitly by launchd)

---

## Build & Install

```bash
swift build -c release
cp .build/release/moving-wallpaper /usr/local/bin/
```

> **Note:** On Apple Silicon Macs, `/usr/local/bin/` may not exist or may require Homebrew. If the copy fails, use `~/.local/bin/` instead (create it with `mkdir -p ~/.local/bin`) and update the `ProgramArguments` path in the plist accordingly.

```bash
cp com.moving-wallpaper.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```

> `launchctl load` still works but is deprecated since macOS 10.11. Use `launchctl bootstrap gui/$(id -u) <plist>` instead to avoid deprecation warnings.

To stop and unload:
```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```
