# Image Support Design

## Goal

Allow each display entry in `config.json` to point at a static image (`.jpg`/`.jpeg`/`.png`) in addition to a video, while keeping the existing video behavior unchanged.

## Config schema change

Rename `DisplayEntry.video` to `DisplayEntry.path` — the field can now hold either a video or an image path, so `video` is misleading.

```json
{
  "displays": [
    { "path": "~/Wallpapers/forest.mp4", "display": 0 },
    { "path": "~/Wallpapers/sunset.jpg", "display": 1 }
  ]
}
```

This is a breaking change to existing `config.json` files (rename `video` → `path`). No backward-compat shim — users update the one key.

Two existing stderr messages reference the old field/concept by name and need updating for consistency:
- `Config.swift`'s malformed-JSON error currently prints `{"video": "...", "display": 0}` — update to `{"path": "...", "display": 0}`.
- `main.swift`'s "video not found at ..." message — update to "path not found at ..." (it now covers both media types).

## Media type detection

Type is inferred from the file extension, not declared explicitly. Add to `Config.swift`:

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

Unrecognized extensions (`.gif`, `.webp`, `.txt`, no extension, etc.) are not auto-detected as video — they fail the classification.

## main.swift dispatch

In the per-entry loop, after the existing file-exists check:

1. Classify the path via `MediaType(path:)`.
2. If `nil`, print a stderr warning (`moving-wallpaper: unrecognized file type for \(path), skipping display \(entry.display)`) and `continue` — consistent with the existing skip-on-failure behavior for missing files and out-of-range displays.
3. If `.video`, attach a `VideoPlayer` as today.
4. If `.image`, attach the new `ImageRenderer`.

The `players` array currently typed `[VideoPlayer]` becomes `[AnyObject]`, since it exists purely to retain the player/renderer instances for the lifetime of the app. No shared protocol is introduced now (YAGNI) — if future work needs per-display teardown/resize, a common interface can be added then.

## ImageRenderer (new file: ImageRenderer.swift)

Mirrors `VideoPlayer`'s shape and lifecycle:

```swift
final class ImageRenderer {
    func attach(to view: NSView, imageURL: URL) {
        ...
    }
}
```

- Loads the image with `NSImage(contentsOf: imageURL)`.
- Obtains a `CGImage` via `NSImage.cgImage(forProposedRect:context:hints:)` — this is not a trivial property and must be called explicitly (passing `nil`/`nil`/`nil` for the proposed rect, context, and hints, since the layer's `contentsGravity` handles fitting, not the image itself).
- If either step fails (`NSImage(contentsOf:)` returns `nil`, or `cgImage(forProposedRect:...)` returns `nil`), print a stderr error and `exit(1)` — matching `VideoPlayer`'s failed-load handling (load failures after the window is already showing are treated as fatal, not skippable, since the file-exists check already passed).
- Renders via a `CALayer`:
  - `view.wantsLayer = true` (must be set explicitly here — for an image-only display entry, `VideoPlayer` is never invoked, so nothing else sets this on the content view)
  - `layer.contents = cgImage`
  - `layer.contentsGravity = .resizeAspectFill` (matches `AVLayerVideoGravity.resizeAspectFill` used by `VideoPlayer`, so video and image entries fill the display identically)
  - `layer.frame = view.bounds`
  - `view.layer?.addSublayer(layer)`
- No looping, no playback state — the layer is set once and stays static.

## Out of scope

- Animated formats (`.gif`, `.webp`) — explicitly unsupported, fall into the "unrecognized extension" skip path.
- Image resizing/cropping options beyond aspect-fill — not configurable, matches existing video behavior.
- Display-change / resize handling for the image layer — same limitation already exists (unaddressed) for the video layer.

## Files touched

- `Sources/moving-wallpaper/Config.swift` — rename field, add `MediaType`.
- `Sources/moving-wallpaper/ImageRenderer.swift` — new file.
- `Sources/moving-wallpaper/main.swift` — dispatch logic, `players` array type change.
- `README.md` — update config example and mention image support.
