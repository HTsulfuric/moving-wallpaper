import AppKit
import CoreGraphics

final class NoteWindow: NSWindow {
    private static let padding: CGFloat = 12

    private let noteScreen: NSScreen
    private let fileURL: URL
    private let noteOrigin: CGPoint
    private let noteWidth: CGFloat
    private let textField = NSTextField(wrappingLabelWithString: "")

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// origin: top-left corner of the note in points, relative to the top-left of screen.frame.
    /// width: fixed note width in points; height is derived from the rendered text.
    init(screen: NSScreen, fileURL: URL, origin: CGPoint, width: CGFloat) {
        noteScreen = screen
        self.fileURL = fileURL
        noteOrigin = origin
        noteWidth = max(width, 1)

        super.init(
            contentRect: .zero,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        let desktopIconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
        level = NSWindow.Level(rawValue: desktopIconLevel + 1)
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary
        ]

        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = false
        // The HUD card is always dark; without this, labelColor turns black in light mode.
        appearance = NSAppearance(named: .darkAqua)

        let cardView = NoteCardView(fileURL: fileURL)
        cardView.material = .hudWindow
        cardView.blendingMode = .behindWindow
        cardView.state = .active
        cardView.wantsLayer = true
        cardView.layer?.cornerRadius = 10
        cardView.layer?.masksToBounds = true

        textField.isEditable = false
        textField.isSelectable = false
        textField.maximumNumberOfLines = 0
        textField.lineBreakMode = .byWordWrapping
        textField.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(textField)

        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: Self.padding),
            textField.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -Self.padding),
            textField.topAnchor.constraint(equalTo: cardView.topAnchor, constant: Self.padding),
            textField.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -Self.padding)
        ])

        contentView = cardView
        reload()

        // orderFront (not makeKeyAndOrderFront) keeps the accessory app inactive.
        orderFront(nil)
    }

    /// Re-read the file and redraw, resizing height to fit while keeping the top-left corner fixed.
    func reload() {
        let contents: String
        let textColor: NSColor
        do {
            contents = try String(contentsOf: fileURL, encoding: .utf8)
            textColor = .labelColor
        } catch {
            fputs("moving-wallpaper: cannot read note at \(fileURL.path): \(error.localizedDescription)\n", stderr)
            contents = "Missing note: \(fileURL.path)"
            textColor = .secondaryLabelColor
        }

        // Files usually end in a newline, which would render as an empty last line.
        var trimmed = Substring(contents)
        while trimmed.last?.isNewline == true { trimmed.removeLast() }

        textField.attributedStringValue = renderedText(String(trimmed), color: textColor)
        resizeToFit()
    }

    private func renderedText(_ contents: String, color: NSColor) -> NSAttributedString {
        let parsed: AttributedString
        do {
            parsed = try AttributedString(
                markdown: contents,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
        } catch {
            parsed = AttributedString(contents)
        }

        let rendered = NSMutableAttributedString(attributedString: NSAttributedString(parsed))
        let fullRange = NSRange(location: 0, length: rendered.length)
        let baseFont = NSFont.systemFont(ofSize: 13)
        rendered.addAttributes([
            .font: baseFont,
            .foregroundColor: color
        ], range: fullRange)

        // AttributedString's Markdown parser records emphasis as a presentation
        // intent. Convert those intents to AppKit fonts for NSTextField.
        let intentKey = NSAttributedString.Key("NSInlinePresentationIntent")
        var fontTraits: [(range: NSRange, traits: NSFontTraitMask)] = []
        rendered.enumerateAttribute(intentKey, in: fullRange) { value, range, _ in
            guard let rawValue = value as? Int else { return }

            var traits: NSFontTraitMask = []
            if rawValue & 1 != 0 { traits.insert(.italicFontMask) }
            if rawValue & 2 != 0 { traits.insert(.boldFontMask) }
            if !traits.isEmpty { fontTraits.append((range, traits)) }
        }
        for (range, traits) in fontTraits {
            let font = NSFontManager.shared.convert(baseFont, toHaveTrait: traits)
            rendered.addAttribute(.font, value: font, range: range)
        }

        return rendered
    }

    private func resizeToFit() {
        let screenFrame = noteScreen.frame
        let windowWidth = min(noteWidth, screenFrame.width)
        let textWidth = max(windowWidth - Self.padding * 2, 1)
        let textBounds = textField.attributedStringValue.boundingRect(
            with: NSSize(width: textWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let lineHeight = ceil(NSFont.systemFont(ofSize: 13).boundingRectForFont.height)
        let naturalHeight = max(ceil(textBounds.height), lineHeight) + Self.padding * 2
        let windowHeight = min(naturalHeight, screenFrame.height)

        let desiredX = screenFrame.minX + noteOrigin.x
        let desiredTop = screenFrame.maxY - noteOrigin.y
        let x = min(max(desiredX, screenFrame.minX), screenFrame.maxX - windowWidth)
        let top = min(max(desiredTop, screenFrame.minY + windowHeight), screenFrame.maxY)

        setFrame(
            NSRect(x: x, y: top - windowHeight, width: windowWidth, height: windowHeight),
            display: true
        )
    }
}

private final class NoteCardView: NSVisualEffectView {
    private let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        NSWorkspace.shared.open(fileURL)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
