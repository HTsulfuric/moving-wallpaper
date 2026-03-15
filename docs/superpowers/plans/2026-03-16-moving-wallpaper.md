# Moving Wallpaper Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a macOS launch agent that plays an MP4 as a seamlessly looping video wallpaper on a chosen display, configured via a JSON file and started automatically on login.

**Architecture:** A borderless `NSWindow` pinned at desktop level (below Finder icons) covers the target display. `AVQueuePlayer` + `AVPlayerLooper` renders the video into that window via `AVPlayerLayer`. A launchd plist starts the binary on login and restarts it on crash.

**Tech Stack:** Swift 5.9+, Swift Package Manager, AppKit, AVFoundation, launchd

---

## Chunk 1: Project Scaffold + Config

### Task 1: Initialize Swift Package

**Files:**
- Create: `Package.swift`
- Create: `Sources/moving-wallpaper/main.swift` (stub)

- [ ] **Step 1: Create Package.swift**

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

- [ ] **Step 2: Create stub main.swift**

```swift
import AppKit

NSLog("moving-wallpaper starting")
```

- [ ] **Step 3: Verify the package builds**

Run: `swift build`
Expected: build succeeds, binary produced at `.build/debug/moving-wallpaper`

- [ ] **Step 4: Commit**

```bash
git add Package.swift Sources/
git commit -m "Init Swift package scaffold"
```

---

### Task 2: Config reader

**Files:**
- Create: `Sources/moving-wallpaper/Config.swift`

- [ ] **Step 1: Create Config.swift**

```swift
import Foundation

struct Config: Decodable {
    let video: String
    let display: Int
}

func loadConfig() -> Config {
    let configPath = ("~/.config/moving-wallpaper/config.json" as NSString).expandingTildeInPath
    let url = URL(fileURLWithPath: configPath)

    guard let data = try? Data(contentsOf: url) else {
        fputs("moving-wallpaper: cannot read config at \(configPath)\n", stderr)
        exit(1)
    }

    let decoder = JSONDecoder()
    guard let config = try? decoder.decode(Config.self, from: data) else {
        fputs("moving-wallpaper: config.json is malformed — expected {\"video\": \"...\", \"display\": 0}\n", stderr)
        exit(1)
    }

    return config
}
```

- [ ] **Step 2: Wire config into main.swift**

Replace `main.swift` with:

```swift
import AppKit

let config = loadConfig()
NSLog("moving-wallpaper: config loaded — video=%@ display=%d", config.video, config.display)
```

- [ ] **Step 3: Create a valid config file to test with**

> Note: `/tmp/test.mp4` does not exist yet — this config is intentionally a placeholder to test that the config reader parses and loads correctly. The video path is validated in Task 4.

```bash
mkdir -p ~/.config/moving-wallpaper
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "video": "/tmp/test.mp4",
  "display": 0
}
EOF
```

- [ ] **Step 4: Build and run to verify config loads**

Run: `swift build && .build/debug/moving-wallpaper`
Expected: log line showing `video=/tmp/test.mp4 display=0`, then exit (no crash)

- [ ] **Step 5: Verify error path — remove the config and re-run**

```bash
mv ~/.config/moving-wallpaper/config.json /tmp/config.json.bak
.build/debug/moving-wallpaper
```
Expected: stderr message `cannot read config at ...`, exit 1

```bash
mv /tmp/config.json.bak ~/.config/moving-wallpaper/config.json
```

- [ ] **Step 6: Commit**

```bash
git add Sources/moving-wallpaper/Config.swift Sources/moving-wallpaper/main.swift
git commit -m "Add config reader with error handling"
```

---

## Chunk 2: Window + Video Player

### Task 3: WallpaperWindow

**Files:**
- Create: `Sources/moving-wallpaper/WallpaperWindow.swift`

- [ ] **Step 1: Create WallpaperWindow.swift**

```swift
import AppKit
import CoreGraphics

final class WallpaperWindow: NSWindow {

    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false,
            screen: screen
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
            .ignoresApplicationPresentationContext,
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
```

- [ ] **Step 2: Wire WallpaperWindow into main.swift**

```swift
import AppKit

NSApp = NSApplication.shared
NSApp.setActivationPolicy(.accessory)

let config = loadConfig()

// Resolve target display — fall back to primary if index is out of range.
let screens = NSScreen.screens
let screen: NSScreen
if config.display < screens.count {
    screen = screens[config.display]
} else {
    fputs("moving-wallpaper: display index \(config.display) out of range, using primary display\n", stderr)
    screen = screens[0]
}

let window = WallpaperWindow(screen: screen)

NSApp.run()
```

- [ ] **Step 3: Build and run — verify a transparent window appears at desktop level**

Run: `swift build && .build/debug/moving-wallpaper`
Expected: the window is invisible (transparent) but desktop icons are still clickable and pass-through works. The static wallpaper remains visible — this is correct, the video layer is not attached yet. Kill with `kill $(pgrep moving-wallpaper)`.

- [ ] **Step 4: Commit**

```bash
git add Sources/moving-wallpaper/WallpaperWindow.swift Sources/moving-wallpaper/main.swift
git commit -m "Add desktop-level NSWindow"
```

---

### Task 4: VideoPlayer

**Files:**
- Create: `Sources/moving-wallpaper/VideoPlayer.swift`

- [ ] **Step 1: Point the config at a real MP4 file**

Use any MP4 you have on disk, or generate a short test clip with ffmpeg (installed via Homebrew):

```bash
# Option A — use an existing file (replace path with yours):
# Update ~/.config/moving-wallpaper/config.json manually.

# Option B — generate a 5-second solid-color test clip with ffmpeg:
ffmpeg -f lavfi -i color=c=blue:s=1920x1080:r=30 -t 5 /tmp/loop.mp4
```

Then update the config:

```bash
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "video": "/tmp/loop.mp4",
  "display": 0
}
EOF
```

Expected: `/tmp/loop.mp4` exists and is a valid MP4 file.

- [ ] **Step 2: Create VideoPlayer.swift**

```swift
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
```

- [ ] **Step 3: Wire VideoPlayer into main.swift**

Replace `main.swift` with the full final version:

```swift
import AppKit

NSApp = NSApplication.shared
NSApp.setActivationPolicy(.accessory)

let config = loadConfig()

let screens = NSScreen.screens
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

// Stored at top level to keep VideoPlayer alive for the duration of the run loop.
var player: VideoPlayer? = VideoPlayer()
player?.attach(to: window.contentView!, videoURL: videoURL)

NSApp.run()
```

- [ ] **Step 4: Build and run — verify video plays seamlessly on the desktop**

Run: `swift build && .build/debug/moving-wallpaper`
Expected: video plays looping behind desktop icons, muted. To verify seamless loop, use a clip with a clear first frame (e.g., the blue test clip from Step 1) and watch for a visible flash or pause at the loop point — there should be none. Kill with `kill $(pgrep moving-wallpaper)`.

- [ ] **Step 5: Verify error path — point config at a missing file**

```bash
# Temporarily set video to a non-existent path
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "video": "/tmp/does-not-exist.mp4",
  "display": 0
}
EOF
.build/debug/moving-wallpaper
```
Expected: stderr `video file not found at /tmp/does-not-exist.mp4`, exit 1.

```bash
# Restore working config
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "video": "/tmp/loop.mp4",
  "display": 0
}
EOF
```

- [ ] **Step 6: Commit**

```bash
git add Sources/moving-wallpaper/VideoPlayer.swift Sources/moving-wallpaper/main.swift
git commit -m "Add AVFoundation video player with seamless loop"
```

---

## Chunk 3: Launch Agent Setup

### Task 5: Release build + install binary

**Files:**
- No new source files (no commit needed — this task only produces a binary, not source changes)

- [ ] **Step 1: Build release binary**

Run: `swift build -c release`
Expected: `.build/release/moving-wallpaper` produced

- [ ] **Step 2: Install to /usr/local/bin**

```bash
cp .build/release/moving-wallpaper /usr/local/bin/moving-wallpaper
```

Expected: no error. Homebrew creates and owns `/usr/local/bin/` on macOS, so this path is writable.

> **Apple Silicon note:** If you get a "Permission denied" error, `/usr/local/bin/` may not exist. Run `mkdir -p ~/.local/bin && cp .build/release/moving-wallpaper ~/.local/bin/` instead, and update the `ProgramArguments` path in the plist (Task 6 Step 1) to the full literal path `/Users/itohleo/.local/bin/moving-wallpaper`. Note: launchd does not expand `~`.

- [ ] **Step 3: Verify binary runs from the installed path**

```bash
/usr/local/bin/moving-wallpaper
```
Expected: video plays on desktop. Kill with `kill $(pgrep moving-wallpaper)`.

> After loading the launch agent in Task 6, use `launchctl bootout` to stop it — not `kill` — or launchd will immediately restart it.

---

### Task 6: launchd plist

**Files:**
- Create: `com.moving-wallpaper.plist`

- [ ] **Step 1: Create the plist in the repo root**

> **Important:** launchd does not expand `~` in plist values. The paths below use the literal expanded home directory for user `itohleo`. If your username differs, replace `/Users/itohleo` with your actual home path.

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
  <string>/Users/itohleo/Library/Logs/moving-wallpaper.log</string>
</dict>
</plist>
```

- [ ] **Step 2: Copy plist to LaunchAgents**

```bash
cp com.moving-wallpaper.plist ~/Library/LaunchAgents/
```

- [ ] **Step 3: Load the launch agent**

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```
Expected: no error output, video starts playing on desktop within a few seconds

- [ ] **Step 4: Verify it's running**

```bash
launchctl list | grep moving-wallpaper
```
Expected: a line showing `com.moving-wallpaper` with a PID (first column)

- [ ] **Step 5: Verify crash recovery — kill the process and watch it restart**

```bash
kill $(launchctl list | grep moving-wallpaper | awk '{print $1}')
sleep 3
launchctl list | grep moving-wallpaper
```
Expected: a new PID appears — launchd restarted the process automatically

- [ ] **Step 6: Verify log file captures errors**

```bash
# Rename the video so it can't be found, then let launchd restart the agent
mv /tmp/loop.mp4 /tmp/loop.mp4.bak
sleep 5
cat ~/Library/Logs/moving-wallpaper.log
```
Expected: `video file not found at ...` appears in the log.

```bash
# Restore the video
mv /tmp/loop.mp4.bak /tmp/loop.mp4
# Restart the agent
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```

- [ ] **Step 7: Commit**

```bash
git add com.moving-wallpaper.plist
git commit -m "Add launchd plist for login auto-start"
```

---

## Chunk 4: Finishing Touches

### Task 7: .gitignore

**Files:**
- Create: `.gitignore`

- [ ] **Step 1: Create .gitignore**

```
.build/
.superpowers/
*.o
*.d
```

- [ ] **Step 2: Commit**

```bash
git add .gitignore
git commit -m "Add .gitignore"
```

---

### Task 8: Smoke test the full flow from scratch

- [ ] **Step 1: Verify log file exists and is readable**

```bash
ls -lh ~/Library/Logs/moving-wallpaper.log
```
Expected: file exists (may be empty if no errors have occurred — that's correct)

- [ ] **Step 2: Unload the agent**

```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```
Expected: video stops, desktop returns to static wallpaper

- [ ] **Step 3: Re-load the agent**

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```
Expected: video starts playing again within a few seconds

- [ ] **Step 4: Log out and log back in (or reboot)**

Expected: video wallpaper starts automatically on login — no manual steps required

- [ ] **Step 5: Final commit**

```bash
git add -A
git commit -m "Complete moving wallpaper implementation"
```

Implementation complete. The moving wallpaper is now a persistent login agent.
