import AppKit

/// The menu-bar glyph. Uses the user's supplied logo when present, otherwise a drawn
/// "E" badge placeholder. Drop the real artwork at `Resources/MenuBarIcon.png`
/// (or .pdf) — any name matching "MenuBarIcon" in the bundle — and it is used verbatim
/// as a template image that macOS tints for light and dark menu bars.
enum MenuBarIcon {
    /// The icon as a template `NSImage` at `size` points square.
    static func image(size: CGFloat = 16) -> NSImage {
        if let supplied = bundled() {
            supplied.isTemplate = true
            supplied.size = NSSize(width: size, height: size)
            return supplied
        }
        return drawnBadge(size: size)
    }

    private static func bundled() -> NSImage? {
        for ext in ["pdf", "png", "tiff"] {
            if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: ext),
               let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }

    /// A solid rounded-square badge with the letter "E" knocked out; template so it adapts
    /// to light and dark menu bars. A neutral placeholder, not any brand mark.
    private static func drawnBadge(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let body = rect.insetBy(dx: 1, dy: 1)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: body, xRadius: size * 0.22, yRadius: size * 0.22).fill()

            let font = NSFont.systemFont(ofSize: size * 0.68, weight: .heavy)
            let letter = NSAttributedString(string: "E", attributes: [
                .font: font,
                .foregroundColor: NSColor.black,
            ])
            let textSize = letter.size()
            let origin = NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2)
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            letter.draw(at: origin)
            return true
        }
        image.isTemplate = true
        return image
    }
}
