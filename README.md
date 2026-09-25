# moving-wallpaper

A macOS launch agent that displays a seamlessly looping video or a static image as your desktop wallpaper, and can show floating desktop notes backed by local text/Markdown files. Supports multiple displays with a different video, image, or note per display. Starts automatically on login. No dock icon, no menu bar — configure once and forget.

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
  ],
  "notes": [
    { "file": "~/notes/todo.md", "display": 1, "x": 40, "y": 80, "width": 360 }
  ]
}
```

- `displays` and `notes` are both optional top-level arrays — a config can have either one or both
- `display` — zero-based index (`0` = primary display, `1` = first external, etc.)
- `path` — absolute path to a video (`.mp4`, `.mov`, `.m4v`) or image (`.jpg`, `.jpeg`, `.png`) file (tilde `~` supported). Type is auto-detected from the extension.
- Unrecognized file extensions are skipped with a warning in the logs
- Disconnected displays are silently skipped — safe to list monitors you don't always have plugged in
- See [Desktop Notes](#desktop-notes) below for the `notes` array

**Migrating from the old single-display format?**

Old:
```json
{ "path": "/path/to/video.mp4", "display": 0 }
```

New:
```json
{ "displays": [{ "path": "/path/to/video.mp4", "display": 0 }] }
```

## Desktop Notes

Floating notes backed by local text/Markdown files, drawn on top of the desktop. Add an entry to the `notes` array:

```json
{ "file": "~/notes/todo.md", "display": 1, "x": 40, "y": 80, "width": 360 }
```

- `file` — path to a text or Markdown file (tilde `~` supported)
- `display` — zero-based display index, same as wallpapers
- `x`, `y` — top-left corner of the note in points, measured from the top-left of that display
- `width` — note width in points; the note is at least square and grows taller to fit the text
- `color` — optional paper color: `yellow` (default), `orange`, `red`, `green`, `blue`, `purple` (Nord Aurora/Frost)
- All fields except `color` are required

Note syntax, one item per line:

- `# Heading` — larger bold line
- `- [ ] task` / `- [x] task` — checkbox; done items are struck through and dimmed
- `- item` — bullet, with wrapped lines indented under the text
- Inline Markdown within a line — bold, italic, `code`, and links

Notes look like sticky notes: square paper with a strip of tape, tilted slightly (the angle is derived from the file path, so it is stable across restarts). They sit above desktop icons and below normal windows, visible on every Space. Text uses HackGen Console NF when installed, falling back to the system monospaced font. Clicking a note opens its file in the default app for that file type — e.g. set `.md` to open in Obsidian or your editor via Finder > Get Info > Open with > Change All. Saving the file updates the note live, including editors that save atomically.

A missing file shows a placeholder and appears once the file is created. A disconnected display skips its notes.

**Tip for AeroSpace users** (or any hotkey tool): bind a key to open your notes folder, e.g. in `aerospace.toml`:

```toml
[mode.main.binding]
alt-cmd-n = 'exec-and-forget open ~/notes'
```

Changing the `notes` array itself requires restarting the agent — see [Changing the Wallpaper or Notes](#changing-the-wallpaper-or-notes).

## Start / Stop / Status

```bash
# Start
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist

# Stop
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.moving-wallpaper.plist

# Check status (shows PID if running)
launchctl list | grep moving-wallpaper
```

## Changing the Wallpaper or Notes

Edit `~/.config/moving-wallpaper/config.json`, then restart the agent so it re-reads the config (`KeepAlive` only restarts it after it exits, not on config edits):

```bash
launchctl kickstart -k gui/$(id -u)/com.moving-wallpaper
```

Editing a note's file does not need a restart — the note updates live.

## Logs

Errors (missing video, malformed config, etc.) are written to:

```
~/Library/Logs/moving-wallpaper.log
```

```bash
cat ~/Library/Logs/moving-wallpaper.log
```
