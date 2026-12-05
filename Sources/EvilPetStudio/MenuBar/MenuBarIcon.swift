import AppKit

/// The menu-bar glyph. Uses the user's supplied logo when present, otherwise the drawn
/// "E" badge: a white block E on a dark grey rounded square, as in the user's reference.
/// Supplied artwork at `Resources/MenuBarIcon.png` (or .pdf) is used as a template image that
/// macOS tints; the drawn badge keeps its own colours, so show it with `.renderingMode(.original)`.
enum MenuBarIcon {
    /// The icon at `size` points square: template when supplied, full colour when drawn.
    static func image(size: CGFloat = 16) -> NSImage {
        if let supplied = bundled() {
            supplied.isTemplate = true
            supplied.size = NSSize(width: size, height: size)
            return supplied
        }
        return drawnBadge(size: size)
    }

    /// True when the user's own artwork is bundled (shown as a tinted template).
    static var isSupplied: Bool { bundled() != nil }

    private static func bundled() -> NSImage? {
        for ext in ["pdf", "png", "tiff"] {
            if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: ext),
               let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }

    /// Dark grey rounded-square badge with a white geometric block "E". Not a template: a template
    /// can only be one colour, which turned the badge white and the E into a dark hole.
    /// Proportions follow the user's reference artwork.
    private static func drawnBadge(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let body = rect.insetBy(dx: 1, dy: 1)
            NSColor(white: 0.17, alpha: 1).setFill()
            NSBezierPath(roundedRect: body, xRadius: size * 0.22, yRadius: size * 0.22).fill()
            NSColor.white.setFill()
            blockE(in: letterFrame(in: rect)).fill()
            return true
        }
        image.isTemplate = false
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
