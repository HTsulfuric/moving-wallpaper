# moving-wallpaper

A macOS launch agent that displays a seamlessly looping video or a static image as your desktop wallpaper. Supports multiple displays with a different video or image per display. Starts automatically on login. No dock icon, no menu bar — configure once and forget.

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

**After every rebuild:** the binary is ad-hoc signed, so its code hash changes and macOS asks again for access to protected folders (Downloads, Desktop, Documents) the first time it opens a video there. Until you click Allow, playback silently waits and only the static wallpaper shows. Either click Allow, or keep videos outside those folders (e.g. `~/Videos`).

## Config

Create `~/.config/moving-wallpaper/config.json`:

```bash
mkdir -p ~/.config/moving-wallpaper
```

```json
{
  "displays": [
    { "path": "/Users/you/Videos/wallpaper.mp4", "display": 0 },
    { "path": "/Users/you/Pictures/wallpaper2.jpg", "display": 1 }
  ]
}
```

- `display` — zero-based index (`0` = primary display, `1` = first external, etc.)
- `path` — absolute path to a video (`.mp4`, `.mov`, `.m4v`) or image (`.jpg`, `.jpeg`, `.png`) file (tilde `~` supported). Type is auto-detected from the extension.
- Unrecognized file extensions are skipped with a warning in the logs
- Disconnected displays are silently skipped — safe to list monitors you don't always have plugged in

**Migrating from the old single-display format?**

Old:
```json
{ "path": "/path/to/video.mp4", "display": 0 }
```

New:
```json
{ "displays": [{ "path": "/path/to/video.mp4", "display": 0 }] }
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

## Changing the Wallpaper

Edit `~/.config/moving-wallpaper/config.json` with the new path. Because `KeepAlive = true` is set in the launch agent, launchd will automatically restart the agent within a few seconds — no manual restart needed.

## Logs

Errors (missing video, malformed config, etc.) are written to:

```
~/Library/Logs/moving-wallpaper.log
```

```bash
cat ~/Library/Logs/moving-wallpaper.log
```
