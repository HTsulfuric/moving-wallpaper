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
Entry point. Reads config, resolves the target display, creates `WallpaperWindow` and `VideoPlayer`, then starts the `NSApplication` run loop. Sets `NSApp.activationPolicy = .prohibited` to suppress dock icon.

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
- `display` — zero-based index into `NSScreen.screens` (0 = primary display)

#### `WallpaperWindow.swift`
Subclass of `NSWindow`. On init:
- Sets `level` to `.desktopIconLevel - 1` (renders below Finder icons)
- Sets `collectionBehavior` to `[.canJoinAllSpaces, .stationary, .ignoresApplicationPresentationContext]` — stays in place across Space switches, does not appear in Mission Control's window list
- `styleMask = .borderless`, `backgroundColor = .clear`, `isOpaque = false`
- Covers the full `frame` of the target `NSScreen`
- `ignoresMouseEvents = true` — clicks pass through to desktop

#### `VideoPlayer.swift`
Manages AVFoundation playback:
- Creates `AVPlayerItem` from the video URL
- Creates `AVQueuePlayer` with that item
- Creates `AVPlayerLooper` linking the looper to the queue player — this is what produces seamless looping
- Creates `AVPlayerLayer`, sized to fill the window's content view
- `videoGravity = .resizeAspectFill` — fills the frame, cropping edges if needed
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

---

## Launch Agent

`com.moving-wallpaper.plist` registered with launchd:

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
</dict>
</plist>
```

User installs by copying the binary and plist, then running `launchctl load`.

---

## Error Handling

- Missing config file → print error to stderr, exit 1
- Malformed JSON → print error to stderr, exit 1
- Invalid display index → fall back to primary display (index 0), log warning
- Missing or unreadable video file → print error to stderr, exit 1
- All errors logged to stderr (captured by launchd in system logs)

---

## Out of Scope

- Multiple simultaneous displays
- UI for picking the video
- Audio playback (video plays muted)
- Support for formats other than MP4
- macOS 13 or earlier

---

## Build & Install

```bash
swift build -c release
cp .build/release/moving-wallpaper /usr/local/bin/
cp com.moving-wallpaper.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.moving-wallpaper.plist
```
