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

    /// A solid rounded-square badge with a geometric block "E" knocked out; template so it adapts
    /// to light and dark menu bars. Proportions follow the user's reference artwork.
    private static func drawnBadge(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let body = rect.insetBy(dx: 1, dy: 1)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: body, xRadius: size * 0.22, yRadius: size * 0.22).fill()

            NSGraphicsContext.current?.compositingOperation = .destinationOut
            blockE(in: letterFrame(in: rect)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Letter box centred in `rect`: 62% of the badge tall, at the reference's 198:388 aspect.
    private static func letterFrame(in rect: NSRect) -> NSRect {
        let height = rect.height * 0.62
        let width = height * 198 / 388
        return NSRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    /// The block "E": a stem plus three equal-height bars; the middle bar is slightly shorter.
    private static func blockE(in frame: NSRect) -> NSBezierPath {
        let stem = frame.width * 0.39
        let bar = frame.height * 0.175
        let middleWidth = frame.width * 0.864
        let middleY = frame.minY + frame.height * 0.425
        let path = NSBezierPath(rect: NSRect(x: frame.minX, y: frame.minY, width: stem, height: frame.height))
        path.append(NSBezierPath(rect: NSRect(x: frame.minX, y: frame.maxY - bar, width: frame.width, height: bar)))
        path.append(NSBezierPath(rect: NSRect(x: frame.minX, y: middleY, width: middleWidth, height: bar)))
        path.append(NSBezierPath(rect: NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: bar)))
        return path
    }
}
