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
- **Config format** — JSON example using the new multi-display format only (old format is dropped; show old → new migration example inline)
- **Start/stop/status commands** — the three launchctl commands users need
- **Changing the video** — edit config.json, launchd will restart the agent automatically (due to KeepAlive)
- **Logs** — `~/Library/Logs/moving-wallpaper.log`

No new source files. No code changes.

---

## Change 2: Multi-Display Support

### Config schema change (breaking)

Old format (dropped):
```json
{
  "video": "/path/to/video.mp4",
  "display": 0
}
```

New format:
```json
{
  "displays": [
    { "video": "/path/to/video1.mp4", "display": 0 },
    { "video": "/path/to/video2.mp4", "display": 1 }
  ]
}
```

The user must manually update `~/.config/moving-wallpaper/config.json` to the new format. The README includes a migration example.

An empty `displays` array (`[]`) is treated the same as all entries failing — causes `exit(1)` with an error message.

### Files changed

#### `Sources/moving-wallpaper/Config.swift`

- Add `DisplayEntry` struct: `{ video: String, display: Int }`
- Replace `Config` struct body: was `{ video: String, display: Int }`, now `{ displays: [DisplayEntry] }`
- Update the malformed-JSON error message to reflect the new schema shape

#### `Sources/moving-wallpaper/main.swift`

Replace the single-display block with a loop over `config.displays`. For each entry, perform these checks **before** creating any objects (all synchronous, so a failed entry can be skipped cleanly):

1. If `entry.display >= screens.count` → `fputs` warning to stderr, `continue`
2. If video file not found (`FileManager.fileExists`) → `fputs` warning to stderr, `continue`
3. Create `WallpaperWindow(screen: screens[entry.display])`
4. If `window.contentView == nil` → `fputs` warning to stderr, `continue`
5. Create `VideoPlayer`, call `attach(to: contentView, videoURL: videoURL)`
6. Append `window` to `windows`, append `player` to `players`

After the loop: if `windows.isEmpty` → `fputs` error + `exit(1)`.

File-level `var windows: [WallpaperWindow] = []` and `var players: [VideoPlayer] = []` keep all instances alive for the run loop lifetime.

### VideoPlayer error handling (unchanged)

`VideoPlayer.swift` is not modified. Its existing KVO callback calls `exit(1)` on `AVPlayerItem.status == .failed`. This means an AVFoundation-level load failure (corrupt file, unsupported codec) still exits the whole app. This is acceptable because:
- The synchronous file-existence check in main.swift catches missing files before the player is created
- AVFoundation failures on local MP4 files are rare edge cases
- Making VideoPlayer non-fatal would require significant refactoring (callbacks or delegation) for minimal benefit

### No changes to

- `WallpaperWindow.swift`
- `VideoPlayer.swift`
- `Package.swift`
- `com.moving-wallpaper.plist`

---

## Error Handling Summary

| Condition | Behavior |
|-----------|----------|
| Empty `displays` array | `exit(1)` — no displays configured |
| `display` index out of range | warn + skip entry (display not connected) |
| Video file not found | warn + skip entry |
| `contentView` nil | warn + skip entry |
| All entries skipped | `exit(1)` — no windows created |
| AVFoundation load failure | `exit(1)` — whole app exits (existing behavior) |

---

## Out of Scope

- Hot-reloading the config without restart
- Reacting to monitor connect/disconnect at runtime
- Deduplication if the same display index appears twice in the config
- Migration script for old config format
