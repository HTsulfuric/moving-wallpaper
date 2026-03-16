# README + Multi-Display Support Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add multi-display support (different video per display, skip disconnected monitors) and a README covering installation, config, and operation.

**Architecture:** `Config.swift` gains a `DisplayEntry` struct and a `displays` array; `main.swift` loops over entries, skipping any whose display is disconnected or video is missing, and exits only if no windows were created. `README.md` is a standalone doc file — no code changes.

**Tech Stack:** Swift 5.9+, AppKit, AVFoundation, Swift Package Manager

---

## Chunk 1: Multi-Display Code Changes

### Task 1: Update Config.swift for multi-display schema

**Files:**
- Modify: `Sources/moving-wallpaper/Config.swift`

- [ ] **Step 1: Replace Config.swift with the new schema**

The new schema introduces `DisplayEntry` and changes `Config` to hold an array of entries. Replace the entire file:

```swift
import Foundation

struct DisplayEntry: Decodable {
    let video: String
    let display: Int
}

struct Config: Decodable {
    let displays: [DisplayEntry]
}

func loadConfig() -> Config {
    let configPath = ("~/.config/moving-wallpaper/config.json" as NSString).expandingTildeInPath
    let url = URL(fileURLWithPath: configPath)

    let data: Data
    do {
        data = try Data(contentsOf: url)
    } catch {
        fputs("moving-wallpaper: cannot read config at \(configPath): \(error.localizedDescription)\n", stderr)
        exit(1)
    }

    let decoder = JSONDecoder()
    do {
        return try decoder.decode(Config.self, from: data)
    } catch {
        fputs("moving-wallpaper: config.json is malformed — expected {\"displays\": [{\"video\": \"...\", \"display\": 0}]}: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
```

- [ ] **Step 2: Update ~/.config/moving-wallpaper/config.json to the new format**

```bash
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "displays": [
    { "video": "/tmp/loop.mp4", "display": 0 }
  ]
}
EOF
```

> **Note:** Do NOT run `swift build` after this step. `main.swift` still references the old `config.video` and `config.display` properties which no longer exist, so the build will fail until Task 2 is complete. Commit directly.

- [ ] **Step 3: Commit**

```bash
git add Sources/moving-wallpaper/Config.swift
git commit -m "Update config schema for multi-display support"
```

---

### Task 2: Update main.swift for multi-display loop

**Files:**
- Modify: `Sources/moving-wallpaper/main.swift`

- [ ] **Step 1: Replace main.swift with the multi-display version**

```swift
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
var players: [VideoPlayer] = []

for entry in config.displays {
    guard entry.display < screens.count else {
        fputs("moving-wallpaper: display \(entry.display) not connected, skipping\n", stderr)
        continue
    }

    let videoPath = (entry.video as NSString).expandingTildeInPath
    guard FileManager.default.fileExists(atPath: videoPath) else {
        fputs("moving-wallpaper: video not found at \(videoPath), skipping display \(entry.display)\n", stderr)
        continue
    }

    let screen = screens[entry.display]
    let window = WallpaperWindow(screen: screen)

    guard let contentView = window.contentView else {
        fputs("moving-wallpaper: window has no content view for display \(entry.display), skipping\n", stderr)
        continue
    }

    let player = VideoPlayer()
    player.attach(to: contentView, videoURL: URL(fileURLWithPath: videoPath))

    windows.append(window)
    players.append(player)
}

guard !windows.isEmpty else {
    fputs("moving-wallpaper: no displays could be configured\n", stderr)
    exit(1)
}

NSApp.run()
```

- [ ] **Step 2: Build and verify it compiles clean**

Run: `swift build`
Expected: `Build complete!` with zero errors and zero warnings.

- [ ] **Step 3: Ensure test video exists, then run and verify video plays**

```bash
# Generate test video if it doesn't already exist
[ -f /tmp/loop.mp4 ] || ffmpeg -f lavfi -i color=c=blue:s=1920x1080:r=30 -t 5 /tmp/loop.mp4

.build/debug/moving-wallpaper &
sleep 3
kill $(pgrep moving-wallpaper) 2>/dev/null || true
```
Expected: video plays on display 0, process stays alive for 3 seconds, then exits cleanly on kill.

- [ ] **Step 4: Verify skip behavior — add a bad entry to config**

```bash
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "displays": [
    { "video": "/tmp/loop.mp4", "display": 0 },
    { "video": "/tmp/does-not-exist.mp4", "display": 1 }
  ]
}
EOF
.build/debug/moving-wallpaper &
sleep 3
kill $(pgrep moving-wallpaper) 2>/dev/null || true
```
Expected: stderr shows `video not found at /tmp/does-not-exist.mp4, skipping display 1`, but process keeps running (display 0 still works).

- [ ] **Step 5: Verify all-fail behavior — set all entries to bad paths**

```bash
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "displays": [
    { "video": "/tmp/does-not-exist.mp4", "display": 0 }
  ]
}
EOF
.build/debug/moving-wallpaper
echo "Exit code: $?"
```
Expected: stderr warning + `no displays could be configured`, exit code 1.

- [ ] **Step 6: Restore working config**

```bash
cat > ~/.config/moving-wallpaper/config.json << 'EOF'
{
  "displays": [
    { "video": "/tmp/loop.mp4", "display": 0 }
  ]
}
EOF
```

- [ ] **Step 7: Commit**

```bash
git add Sources/moving-wallpaper/main.swift
git commit -m "Add multi-display support with per-entry skip on failure"
```

---

### Task 3: Rebuild release binary and reload launch agent

**Files:**
- No source changes — binary install only (no commit needed)

- [ ] **Step 1: Build release binary**

Run: `swift build -c release`
Expected: `Build complete!`

- [ ] **Step 2: Install new binary**

```bash
cp .build/release/moving-wallpaper ~/.local/bin/moving-wallpaper
```

- [ ] **Step 3: Reload the launch agent**

> The plist must already be installed at `~/Library/LaunchAgents/com.moving-wallpaper.plist` from the original setup. If it's missing, copy it: `cp com.moving-wallpaper.plist ~/Library/LaunchAgents/`

```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```
Expected: no error output, video plays on display 0 within a few seconds.

- [ ] **Step 4: Verify it's running**

```bash
launchctl list | grep moving-wallpaper
```
Expected: line with PID and exit code 0.

---

## Chunk 2: README

### Task 4: Write README.md

**Files:**
- Create: `README.md`

- [ ] **Step 1: Create README.md in the repo root**

```markdown
# moving-wallpaper

A macOS launch agent that plays a seamlessly looping MP4 video as your desktop wallpaper. Supports multiple displays with a different video per display. Starts automatically on login. No dock icon, no menu bar — configure once and forget.

## Requirements

- macOS 14 (Sonoma) or later
- [Homebrew](https://brew.sh) — ensures `/usr/local/bin/` exists
- Swift 5.9+ (`xcode-select --install` or full Xcode)

## Build & Install

```bash
# 1. Clone and build
git clone https://github.com/HTsulfuric/moving-wallpaper.git
cd moving-wallpaper
swift build -c release

# 2. Install binary
mkdir -p ~/.local/bin
cp .build/release/moving-wallpaper ~/.local/bin/

# 3. Edit the plist to match your username (launchd does not expand ~)
#    Open com.moving-wallpaper.plist and replace all occurrences of
#    /Users/itohleo with /Users/<your-username>

# 4. Install launch agent
cp com.moving-wallpaper.plist ~/Library/LaunchAgents/

# 5. Start it
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist
```

## Config

Create `~/.config/moving-wallpaper/config.json`:

```bash
mkdir -p ~/.config/moving-wallpaper
```

```json
{
  "displays": [
    { "video": "/Users/you/Videos/wallpaper.mp4", "display": 0 },
    { "video": "/Users/you/Videos/wallpaper2.mp4", "display": 1 }
  ]
}
```

- `display` — zero-based index (`0` = primary display, `1` = first external, etc.)
- `video` — absolute path to an MP4 file (tilde `~` supported)
- Disconnected displays are silently skipped — safe to list monitors you don't always have plugged in

**Migrating from the old single-display format?**

Old:
```json
{ "video": "/path/to/video.mp4", "display": 0 }
```

New:
```json
{ "displays": [{ "video": "/path/to/video.mp4", "display": 0 }] }
```

## Start / Stop / Status

```bash
# Start
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist

# Stop
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist

# Check status (shows PID if running)
launchctl list | grep moving-wallpaper
```

## Changing the Video

Edit `~/.config/moving-wallpaper/config.json` with the new path. Because `KeepAlive = true` is set in the launch agent, launchd will automatically restart the agent within a few seconds — no manual restart needed.

## Logs

Errors (missing video, malformed config, etc.) are written to:

```
~/Library/Logs/moving-wallpaper.log
```

```bash
cat ~/Library/Logs/moving-wallpaper.log
```
```

- [ ] **Step 2: Verify the file renders correctly**

```bash
cat README.md | head -5
```
Expected: first line is `# moving-wallpaper`

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "Add README"
```
