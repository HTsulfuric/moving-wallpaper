import AppKit
import CoreGraphics

final class NoteWindow: NSWindow {
    private static let padding: CGFloat = 16
    // Extra room above the text for the tape strip.
    private static let topPadding: CGFloat = 24

    private let noteScreen: NSScreen
    private let fileURL: URL
    private let noteOrigin: CGPoint
    private let noteWidth: CGFloat
    private let tilt: CGFloat
    private let tapeTilt: CGFloat
    private let paperView: PaperView
    private let tapeView = TapeView()
    private let textField = NSTextField(wrappingLabelWithString: "")

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// origin: top-left corner of the note in points, relative to the top-left of screen.frame.
    /// width: fixed note width in points; height is at least the width (a square sticky)
    /// and grows to fit the text.
    init(screen: NSScreen, fileURL: URL, origin: CGPoint, width: CGFloat, color: NoteColor) {
        noteScreen = screen
        self.fileURL = fileURL
        noteOrigin = origin
        noteWidth = max(width, 80)
        paperView = PaperView(color: color.paper)

        // Derive the tilt from the path so each note keeps its angle across restarts.
        // (String.hashValue is seeded per launch, so it can't be used here.)
        let seed = fileURL.path.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        // 0.6°–1.8° either way: enough to read as hand-placed, never accidentally straight.
        let magnitude = 0.6 + CGFloat(seed % 121) / 100
        tilt = (seed / 121) % 2 == 0 ? magnitude : -magnitude
        tapeTilt = (CGFloat((seed / 242) % 601) / 100) - 3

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
        // No window shadow: a floating shadow is what makes a note read as a popup.
        // The paper draws its own short contact shadow instead.
        hasShadow = false
        ignoresMouseEvents = false

        let container = NoteContainerView(fileURL: fileURL)
        container.wantsLayer = true

        textField.isEditable = false
        textField.isSelectable = false
        textField.drawsBackground = false
        textField.maximumNumberOfLines = 0
        textField.lineBreakMode = .byWordWrapping

        paperView.addSubview(textField)
        container.addSubview(paperView)
        container.addSubview(tapeView)
        contentView = container

        reload()

        // orderFront (not makeKeyAndOrderFront) keeps the accessory app inactive.
        orderFront(nil)
    }

    /// Re-read the file and redraw, resizing height to fit while keeping the top-left corner fixed.
    func reload() {
        let rendered: NSAttributedString
        do {
            let contents = try String(contentsOf: fileURL, encoding: .utf8)
            rendered = NoteText.render(contents)
        } catch {
            fputs("moving-wallpaper: cannot read note at \(fileURL.path): \(error.localizedDescription)\n", stderr)
            rendered = NoteText.placeholder("Missing note: \(fileURL.path)")
        }

        textField.attributedStringValue = rendered
        layoutNote()
    }

    private func layoutNote() {
        let screenFrame = noteScreen.frame
        let paperWidth = min(noteWidth, screenFrame.width)
        let textWidth = paperWidth - Self.padding * 2
        let textHeight = ceil(textField.attributedStringValue.boundingRect(
            with: NSSize(width: textWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height)
        let paperHeight = min(
            max(textHeight + Self.topPadding + Self.padding, paperWidth),
            screenFrame.height
        )

        // The window is larger than the paper so the tilted corners, tape overhang
        // and shadow are not clipped.
        let radians = abs(tilt) * .pi / 180
        let margin = 18 + ceil(max(paperWidth, paperHeight) * sin(radians))

        let desiredX = screenFrame.minX + noteOrigin.x
        let desiredTop = screenFrame.maxY - noteOrigin.y
        let x = min(max(desiredX, screenFrame.minX), screenFrame.maxX - paperWidth)
        let top = min(max(desiredTop, screenFrame.minY + paperHeight), screenFrame.maxY)

        setFrame(
            NSRect(
                x: x - margin,
                y: top - paperHeight - margin,
                width: paperWidth + margin * 2,
                height: paperHeight + margin * 2
            ),
            display: false
        )

        // frameCenterRotation rotates around the frame's center, so reset it before
        // assigning a new frame, then rotate again.
        paperView.frameCenterRotation = 0
        paperView.frame = NSRect(x: margin, y: margin, width: paperWidth, height: paperHeight)
        textField.frame = NSRect(
            x: Self.padding,
            y: Self.padding,
            width: textWidth,
            height: paperHeight - Self.topPadding - Self.padding
        )
        paperView.frameCenterRotation = tilt

        // Keep the tape centered on the paper's (rotated) top edge.
        let tapeSize = NSSize(width: min(84, paperWidth * 0.4), height: 22)
        let center = NSPoint(x: margin + paperWidth / 2, y: margin + paperHeight / 2)
        let tiltRadians = tilt * .pi / 180
        let topCenter = NSPoint(
            x: center.x - (paperHeight / 2) * sin(tiltRadians),
            y: center.y + (paperHeight / 2) * cos(tiltRadians)
        )
        tapeView.frameCenterRotation = 0
        tapeView.frame = NSRect(
            x: topCenter.x - tapeSize.width / 2,
            y: topCenter.y - tapeSize.height / 2,
            width: tapeSize.width,
            height: tapeSize.height
        )
        tapeView.frameCenterRotation = tilt + tapeTilt

        contentView?.needsDisplay = true
    }
}

extension NoteColor {
    // Nord Aurora and Frost, used as paper colors.
    var paper: NSColor {
        switch self {
        case .yellow: return NSColor(hex: 0xEBCB8B)
        case .orange: return NSColor(hex: 0xD08770)
        case .red: return NSColor(hex: 0xBF616A)
        case .green: return NSColor(hex: 0xA3BE8C)
        case .blue: return NSColor(hex: 0x88C0D0)
        case .purple: return NSColor(hex: 0xB48EAD)
        }
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Turns a note file into styled text: `# ` headings, `- [ ]`/`- [x]` todos,
/// `- ` bullets, and inline Markdown (bold, italic, code, links) within each line.
private enum NoteText {
    static let ink = NSColor(hex: 0x2E3440)       // Nord0
    static let linkInk = NSColor(hex: 0x5E81AC)   // Nord10

    static func font(size: CGFloat, bold: Bool = false) -> NSFont {
        let name = bold ? "HackGenConsoleNF-Bold" : "HackGenConsoleNF-Regular"
        return NSFont(name: name, size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    static func placeholder(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: font(size: 12),
            .foregroundColor: ink.withAlphaComponent(0.5),
            .obliqueness: 0.15
        ])
    }

    static func render(_ contents: String) -> NSAttributedString {
        // Files usually end in a newline, which would render as an empty last line.
        var trimmed = Substring(contents)
        while trimmed.last?.isNewline == true { trimmed.removeLast() }

        let result = NSMutableAttributedString()
        for (index, rawLine) in trimmed.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n")) }
            result.append(renderLine(String(rawLine.trimmingSuffix(while: { $0 == "\r" }))))
        }
        return result
    }

    private static func renderLine(_ line: String) -> NSAttributedString {
        var body = line
        var prefix = ""
        var baseFont = font(size: 13)
        var color = ink
        var done = false
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2

        if let match = line.wholeMatch(of: #/#{1,6}\s+(.*)/#) {
            body = String(match.1)
            baseFont = font(size: 16, bold: true)
            paragraph.paragraphSpacing = 4
        } else if let match = line.wholeMatch(of: #/(\s*)[-*]\s+\[([ xX])\]\s+(.*)/#) {
            done = match.2 != " "
            prefix = String(match.1) + (done ? "☑ " : "☐ ")
            body = String(match.3)
            if done { color = ink.withAlphaComponent(0.45) }
        } else if let match = line.wholeMatch(of: #/(\s*)[-*]\s+(.*)/#) {
            prefix = String(match.1) + "• "
            body = String(match.2)
        }

        // Hanging indent: wrapped lines of a todo or bullet align after the marker.
        if !prefix.isEmpty {
            paragraph.headIndent = (prefix as NSString).size(withAttributes: [.font: baseFont]).width
        }

        let rendered = NSMutableAttributedString(string: prefix)
        rendered.append(inlineMarkdown(body, baseFont: baseFont))
        let fullRange = NSRange(location: 0, length: rendered.length)
        rendered.addAttribute(.paragraphStyle, value: paragraph, range: fullRange)
        rendered.addAttribute(.foregroundColor, value: color, range: fullRange)
        rendered.enumerateAttribute(.link, in: fullRange) { value, range, _ in
            if value != nil { rendered.addAttribute(.foregroundColor, value: linkInk, range: range) }
        }
        rendered.enumerateAttribute(.font, in: fullRange) { value, range, _ in
            if value == nil { rendered.addAttribute(.font, value: baseFont, range: range) }
        }
        if done {
            let bodyRange = NSRange(location: (prefix as NSString).length,
                                    length: rendered.length - (prefix as NSString).length)
            rendered.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: bodyRange)
        }
        return rendered
    }

    private static func inlineMarkdown(_ text: String, baseFont: NSFont) -> NSAttributedString {
        let parsed = (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)

        let rendered = NSMutableAttributedString(attributedString: NSAttributedString(parsed))
        let fullRange = NSRange(location: 0, length: rendered.length)
        rendered.addAttribute(.font, value: baseFont, range: fullRange)

        // The Markdown parser records emphasis as an inline presentation intent;
        // map it onto fonts. HackGen has no italic face, so italics are slanted.
        let intentKey = NSAttributedString.Key("NSInlinePresentationIntent")
        rendered.enumerateAttribute(intentKey, in: fullRange) { value, range, _ in
            guard let rawValue = value as? Int else { return }
            if rawValue & 1 != 0 { rendered.addAttribute(.obliqueness, value: 0.15, range: range) }
            if rawValue & 2 != 0 {
                rendered.addAttribute(.font, value: font(size: baseFont.pointSize, bold: true), range: range)
            }
            if rawValue & 4 != 0 {
                rendered.addAttribute(.backgroundColor, value: ink.withAlphaComponent(0.1), range: range)
            }
        }
        return rendered
    }
}

private extension Substring {
    func trimmingSuffix(while predicate: (Character) -> Bool) -> Substring {
        var result = self
        while let last = result.last, predicate(last) { result.removeLast() }
        return result
    }
}

/// The sticky paper: flat color with a faint top-to-bottom shade and a short contact
/// shadow concentrated under the bottom edge, as if the note is stuck to the screen.
private final class PaperView: NSView {
    private let color: NSColor

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 4
        layer?.shadowOffset = CGSize(width: 0, height: -3)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        // Shadow only from the lower part of the paper, so the top looks pressed flat.
        let shadowRect = NSRect(x: 3, y: 0, width: bounds.width - 6, height: bounds.height * 0.6)
        layer?.shadowPath = CGPath(rect: shadowRect, transform: nil)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let top = color.blended(withFraction: 0.12, of: .white) ?? color
        let bottom = color.blended(withFraction: 0.06, of: .black) ?? color
        NSGradient(starting: bottom, ending: top)?.draw(in: bounds, angle: 90)
    }
}

/// Translucent tape with torn ends.
private final class TapeView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let teeth = 4
        let depth: CGFloat = 2.5
        let step = bounds.height / CGFloat(teeth)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: depth, y: 0))
        path.line(to: NSPoint(x: bounds.width - depth, y: 0))
        for tooth in 0..<teeth {
            let y = CGFloat(tooth) * step
            path.line(to: NSPoint(x: bounds.width, y: y + step / 2))
            path.line(to: NSPoint(x: bounds.width - depth, y: y + step))
        }
        path.line(to: NSPoint(x: depth, y: bounds.height))
        for tooth in (0..<teeth).reversed() {
            let y = CGFloat(tooth) * step
            path.line(to: NSPoint(x: 0, y: y + step / 2))
            path.line(to: NSPoint(x: depth, y: y))
        }
        path.close()

        NSColor(white: 0.97, alpha: 0.55).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.35).setStroke()
        path.lineWidth = 0.5
        path.stroke()
    }
}

private final class NoteContainerView: NSView {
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

    // Take clicks for the whole note instead of letting the label or tape swallow them.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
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
