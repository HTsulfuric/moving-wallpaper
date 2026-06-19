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
