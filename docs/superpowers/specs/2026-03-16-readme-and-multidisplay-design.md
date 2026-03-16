# README + Multi-Display Support — Design Spec

**Date:** 2026-03-16
**Project:** moving-wallpaper

---

## Overview

Two independent additions to the existing moving-wallpaper macOS launch agent:

1. **README.md** — user-facing documentation covering installation, config, and operation
2. **Multi-display support** — extend the app to play a different video on each specified display

---

## Change 1: README.md

A single `README.md` in the repo root. Contents:

- **What it does** — one-sentence description
- **Requirements** — macOS 14+, Homebrew, Swift
- **Build & Install** — `swift build -c release`, copy binary, copy plist, `launchctl bootstrap`
- **Config format** — JSON example with all fields documented (multi-display format)
- **Start/stop/status commands** — the three launchctl commands users need
- **Changing the video** — edit config, no restart needed (launchd restarts automatically)
- **Logs** — location of the log file for debugging

No new source files. No code changes.

---

## Change 2: Multi-Display Support

### Config schema change (breaking)

Current:
```json
{
  "video": "/path/to/video.mp4",
  "display": 0
}
```

New:
```json
{
  "displays": [
    { "video": "/path/to/video1.mp4", "display": 0 },
    { "video": "/path/to/video2.mp4", "display": 1 }
  ]
}
```

The old single-display format is dropped. The user's `~/.config/moving-wallpaper/config.json` must be updated manually to the new format.

### Files changed

#### `Sources/moving-wallpaper/Config.swift`

- Add `DisplayEntry` struct: `{ video: String, display: Int }`
- Change `Config` struct: `{ displays: [DisplayEntry] }` (drops `video` and `display` top-level fields)
- Update error message to reflect new schema shape

#### `Sources/moving-wallpaper/main.swift`

Replace the single-display logic with a loop over `config.displays`:

- For each entry:
  - If `entry.display >= screens.count` → log warning to stderr, `continue`
  - If video file not found at `entry.video` → log warning to stderr, `continue`
  - If `window.contentView == nil` → log warning to stderr, `continue`
  - Otherwise: create `WallpaperWindow` + `VideoPlayer`, store both in top-level arrays to keep them alive
- After the loop: if zero windows were created → `fputs` error + `exit(1)`

Top-level arrays `var windows: [WallpaperWindow]` and `var players: [VideoPlayer]` keep all instances alive for the duration of the run loop.

### Error handling

Per-entry errors are non-fatal (warn + skip). Only a total failure (no displays configured) causes `exit(1)`. This means the app continues running on all reachable displays even if one entry has a bad video path or a disconnected monitor.

### No changes to

- `WallpaperWindow.swift` — unchanged
- `VideoPlayer.swift` — unchanged
- `Package.swift` — unchanged
- `com.moving-wallpaper.plist` — unchanged

---

## Out of Scope

- Hot-reloading the config without restart
- Reacting to monitor connect/disconnect at runtime
- Deduplication if the same display index appears twice in the config
