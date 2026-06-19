# Image Support Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let each display entry in `config.json` point at a static image (`.jpg`/`.jpeg`/`.png`) in addition to a video, rendered as a static desktop wallpaper layer.

**Architecture:** Rename `DisplayEntry.video` → `.path`. Add a pure `MediaType` classifier (extension → `.video`/`.image`/`nil`) to `Config.swift`, unit-tested via a new XCTest target. Add a new `ImageRenderer` class mirroring `VideoPlayer`'s shape. `main.swift` classifies each entry's path and dispatches to `VideoPlayer` or `ImageRenderer`.

**Tech Stack:** Swift 5.9, AppKit, AVFoundation, XCTest (Swift Package Manager).

**Spec:** `docs/superpowers/specs/2026-06-19-image-support-design.md`

---

## Chunk 1: Config changes + MediaType (TDD)

### Task 1: Add a test target to Package.swift

**Files:**
- Modify: `Package.swift`

- [ ] **Step 1: Edit Package.swift to add a test target**

Replace the full contents of `Package.swift` with:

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
        ),
        .testTarget(
            name: "moving-wallpaperTests",
            dependencies: ["moving-wallpaper"],
            path: "Tests/moving-wallpaperTests"
        )
    ]
)
```

- [ ] **Step 2: Create the test directory placeholder**

Run: `mkdir -p Tests/moving-wallpaperTests`

- [ ] **Step 3: Commit**

```bash
git add Package.swift
git commit -m "Add test target to Package.swift"
```

---

### Task 2: MediaType classifier (TDD)

**Files:**
- Create: `Tests/moving-wallpaperTests/MediaTypeTests.swift`
- Modify: `Sources/moving-wallpaper/Config.swift`

- [ ] **Step 1: Write the failing test**

Create `Tests/moving-wallpaperTests/MediaTypeTests.swift`:

```swift
import XCTest
@testable import moving_wallpaper

final class MediaTypeTests: XCTestCase {
    func testVideoExtensions() {
        XCTAssertEqual(MediaType(path: "/a/b.mp4"), .video)
        XCTAssertEqual(MediaType(path: "/a/b.mov"), .video)
        XCTAssertEqual(MediaType(path: "/a/b.m4v"), .video)
        XCTAssertEqual(MediaType(path: "/a/b.MP4"), .video) // case-insensitive
    }

    func testImageExtensions() {
        XCTAssertEqual(MediaType(path: "/a/b.jpg"), .image)
        XCTAssertEqual(MediaType(path: "/a/b.jpeg"), .image)
        XCTAssertEqual(MediaType(path: "/a/b.png"), .image)
        XCTAssertEqual(MediaType(path: "/a/b.PNG"), .image) // case-insensitive
    }

    func testUnrecognizedExtensionReturnsNil() {
        XCTAssertNil(MediaType(path: "/a/b.gif"))
        XCTAssertNil(MediaType(path: "/a/b.txt"))
        XCTAssertNil(MediaType(path: "/a/b"))
    }
}
```

Note: the module name for `@testable import` is `moving_wallpaper` (SwiftPM replaces `-` with `_` in module names derived from the target name `moving-wallpaper`).

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter MediaTypeTests`
Expected: FAIL — `MediaType` does not exist (compile error).

- [ ] **Step 3: Implement MediaType in Config.swift**

Add this to `Sources/moving-wallpaper/Config.swift`, above `struct DisplayEntry`:

```swift
enum MediaType {
    case video, image

    init?(path: String) {
        switch (path as NSString).pathExtension.lowercased() {
        case "mp4", "mov", "m4v": self = .video
        case "jpg", "jpeg", "png": self = .image
        default: return nil
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter MediaTypeTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add Tests/moving-wallpaperTests/MediaTypeTests.swift Sources/moving-wallpaper/Config.swift
git commit -m "Add MediaType classifier with tests"
```

---

### Task 3: Rename DisplayEntry.video to .path

**Files:**
- Modify: `Sources/moving-wallpaper/Config.swift`

- [ ] **Step 1: Rename the field and update the error message**

In `Sources/moving-wallpaper/Config.swift`, change:

```swift
struct DisplayEntry: Decodable {
    let video: String
    let display: Int
}
```

to:

```swift
struct DisplayEntry: Decodable {
    let path: String
    let display: Int
}
```

And update the malformed-config error message from:

```swift
fputs("moving-wallpaper: config.json is malformed — expected {\"displays\": [{\"video\": \"...\", \"display\": 0}]}: \(error.localizedDescription)\n", stderr)
```

to:

```swift
fputs("moving-wallpaper: config.json is malformed — expected {\"displays\": [{\"path\": \"...\", \"display\": 0}]}: \(error.localizedDescription)\n", stderr)
```

- [ ] **Step 2: Build to confirm main.swift now fails to compile (expected — fixed in next task)**

Run: `swift build 2>&1 | tail -20`
Expected: error in `main.swift` — `value of type 'DisplayEntry' has no member 'video'`. This confirms the rename took effect; main.swift is fixed in Task 4.

- [ ] **Step 3: Commit**

```bash
git add Sources/moving-wallpaper/Config.swift
git commit -m "Rename DisplayEntry.video to .path"
```

---

## Chunk 2: ImageRenderer + main.swift dispatch

### Task 4: Create ImageRenderer

**Files:**
- Create: `Sources/moving-wallpaper/ImageRenderer.swift`

- [ ] **Step 1: Write ImageRenderer.swift**

```swift
import AppKit

final class ImageRenderer {
    func attach(to view: NSView, imageURL: URL) {
        guard let image = NSImage(contentsOf: imageURL),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            fputs("moving-wallpaper: failed to load image at \(imageURL.path)\n", stderr)
            exit(1)
        }

        view.wantsLayer = true

        let layer = CALayer()
        layer.contents = cgImage
        layer.contentsGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer?.addSublayer(layer)
    }
}
```

This is plain wiring with no testable pure logic (NSImage/CALayer require a live AppKit environment) — verified via build + manual run in Task 7, not unit tests.

- [ ] **Step 2: Build to confirm it compiles standalone**

Run: `swift build 2>&1 | grep -i ImageRenderer`
Expected: no output (no errors referencing ImageRenderer.swift). The pre-existing main.swift error from Task 3 will still show separately.

- [ ] **Step 3: Commit**

```bash
git add Sources/moving-wallpaper/ImageRenderer.swift
git commit -m "Add ImageRenderer"
```

---

### Task 5: Wire dispatch logic into main.swift

**Files:**
- Modify: `Sources/moving-wallpaper/main.swift`

- [ ] **Step 1: Update main.swift**

Replace the body of the `for entry in config.displays` loop. Current code (`Sources/moving-wallpaper/main.swift:18-43`):

```swift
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
```

Replace with:

```swift
for entry in config.displays {
    guard entry.display < screens.count else {
        fputs("moving-wallpaper: display \(entry.display) not connected, skipping\n", stderr)
        continue
    }

    let path = (entry.path as NSString).expandingTildeInPath
    guard FileManager.default.fileExists(atPath: path) else {
        fputs("moving-wallpaper: path not found at \(path), skipping display \(entry.display)\n", stderr)
        continue
    }

    guard let mediaType = MediaType(path: path) else {
        fputs("moving-wallpaper: unrecognized file type for \(path), skipping display \(entry.display)\n", stderr)
        continue
    }

    let screen = screens[entry.display]
    let window = WallpaperWindow(screen: screen)

    guard let contentView = window.contentView else {
        fputs("moving-wallpaper: window has no content view for display \(entry.display), skipping\n", stderr)
        continue
    }

    switch mediaType {
    case .video:
        let player = VideoPlayer()
        player.attach(to: contentView, videoURL: URL(fileURLWithPath: path))
        players.append(player)
    case .image:
        let renderer = ImageRenderer()
        renderer.attach(to: contentView, imageURL: URL(fileURLWithPath: path))
        players.append(renderer)
    }

    windows.append(window)
}
```

Also update the array declaration (`Sources/moving-wallpaper/main.swift:16`) from:

```swift
var players: [VideoPlayer] = []
```

to:

```swift
var players: [AnyObject] = []
```

- [ ] **Step 2: Build the full project**

Run: `swift build 2>&1 | tail -20`
Expected: builds with no errors.

- [ ] **Step 3: Commit**

```bash
git add Sources/moving-wallpaper/main.swift
git commit -m "Dispatch display entries to VideoPlayer or ImageRenderer by media type"
```

---

## Chunk 3: Docs + manual verification

### Task 6: Update README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update the intro line**

`README.md:3` currently:

```markdown
A macOS launch agent that plays a seamlessly looping MP4 video as your desktop wallpaper. Supports multiple displays with a different video per display. Starts automatically on login. No dock icon, no menu bar — configure once and forget.
```

Change to:

```markdown
A macOS launch agent that displays a seamlessly looping video or a static image as your desktop wallpaper. Supports multiple displays with a different video or image per display. Starts automatically on login. No dock icon, no menu bar — configure once and forget.
```

- [ ] **Step 2: Update the Config section**

`README.md:42-53` currently:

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

Change to:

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
- Disconnected displays are silently skipped — safe to list monitors you don't always have plugged in
- Unrecognized file extensions are skipped with a warning in the logs

- [ ] **Step 3: Update the migration example**

`README.md:55-65` currently:

```markdown
**Migrating from the old single-display format?**

Old:
```json
{ "video": "/path/to/video.mp4", "display": 0 }
```

New:
```json
{ "displays": [{ "video": "/path/to/video.mp4", "display": 0 }] }
```
```

Change the field name in both JSON snippets from `"video"` to `"path"`, keeping the rest of the migration text as-is.

- [ ] **Step 4: Update the "Changing the Video" section heading and body**

`README.md:80-82` currently:

```markdown
## Changing the Video

Edit `~/.config/moving-wallpaper/config.json` with the new path. Because `KeepAlive = true` is set in the launch agent, launchd will automatically restart the agent within a few seconds — no manual restart needed.
```

Change heading to `## Changing the Wallpaper` (body text already generic, no change needed).

- [ ] **Step 5: Commit**

```bash
git add README.md
git commit -m "Update README for image support"
```

---

### Task 7: Manual end-to-end verification

**Files:** none (verification only)

- [ ] **Step 1: Run the full test suite**

Run: `swift test`
Expected: all tests pass (the 3 `MediaTypeTests` cases).

- [ ] **Step 2: Build release binary**

Run: `swift build -c release 2>&1 | tail -20`
Expected: builds with no errors.

- [ ] **Step 3: Manually verify image rendering**

Use the `@run` skill (or manually): create a test config pointing at one video and one `.png`/`.jpg` image across two displays (or one display if only one is available), run the built binary, and visually confirm:
- The video display still loops as before.
- The image display shows the static image filling the screen (aspect-fill, no stretching artifacts beyond expected cropping).

Example test config:

```json
{
  "displays": [
    { "path": "~/Pictures/test-image.jpg", "display": 0 }
  ]
}
```

Run: `.build/release/moving-wallpaper` (with `~/.config/moving-wallpaper/config.json` pointing at the test config), then check the desktop visually. Kill with `killall moving-wallpaper` when done observing.

- [ ] **Step 4: Verify skip behavior for unrecognized extensions**

Create a config entry pointing at a `.txt` or `.gif` file, run the binary, and confirm stderr prints `moving-wallpaper: unrecognized file type for ..., skipping display ...` and the app continues running for other valid entries (or exits cleanly with "no displays could be configured" if it was the only entry).
