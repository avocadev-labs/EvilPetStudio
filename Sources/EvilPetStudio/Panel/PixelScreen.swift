import SwiftUI

/// A 128 × 64 monochrome frame, drawn like the EVIL PET's OLED (2:1, one lit pixel per cell).
struct PixelFrame {
    static let width = 128
    static let height = 64
    private(set) var lit = Set<Int>()

    mutating func set(_ x: Int, _ y: Int) {
        guard (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return }
        lit.insert(y * Self.width + x)
    }

    mutating func clear(_ x: Int, _ y: Int) { lit.remove(y * Self.width + x) }

    /// 1024 bytes, row-major, MSB first: the EVIL PET Link `/evp/oled` blob.
    var packed: Data {
        var bytes = [UInt8](repeating: 0, count: Self.width * Self.height / 8)
        for index in lit { bytes[index >> 3] |= 0x80 >> UInt8(index & 7) }
        return Data(bytes)
    }

    mutating func hLine(_ x0: Int, _ x1: Int, _ y: Int) { for x in min(x0, x1)...max(x0, x1) { set(x, y) } }
    mutating func vLine(_ x: Int, _ y0: Int, _ y1: Int) { for y in min(y0, y1)...max(y0, y1) { set(x, y) } }

    mutating func frame(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        hLine(x, x + w - 1, y); hLine(x, x + w - 1, y + h - 1)
        vLine(x, y, y + h - 1); vLine(x + w - 1, y, y + h - 1)
    }

    mutating func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        guard w > 0, h > 0 else { return }
        for row in y..<(y + h) { hLine(x, x + w - 1, row) }
    }

    /// Upward-pointing filled triangle with its tip at (x, y).
    mutating func triangleUp(_ x: Int, _ y: Int, size: Int) {
        for row in 0..<size { hLine(x - row, x + row, y + row) }
    }

    /// Draws `text` in the 5 × 7 font at `scale`; `bold` thickens vertical strokes by one pixel,
    /// like the PET's large headings. Returns the width used.
    @discardableResult
    mutating func text(_ text: String, _ x: Int, _ y: Int, scale: Int = 1, bold: Bool = false) -> Int {
        var cursor = x
        for character in text {
            let rows = PixelFont.glyph(character)
            for (row, bits) in rows.enumerated() {
                for column in 0..<5 where bits & (0b10000 >> column) != 0 {
                    fill(cursor + column * scale, y + row * scale, scale + (bold ? 1 : 0), scale)
                }
            }
            cursor += 6 * scale
        }
        return cursor - x - scale
    }

    /// Draws one 3 × 5 glyph (the meter strip's L / R); `lit: false` knocks it out of a filled area.
    mutating func tinyGlyph(_ character: Character, _ x: Int, _ y: Int, lit: Bool = true) {
        for (row, bits) in PixelFont.tinyGlyph(character).enumerated() {
            for column in 0..<3 where bits & (0b100 >> column) != 0 {
                if lit { set(x + column, y + row) } else { clear(x + column, y + row) }
            }
        }
    }

    static func textWidth(_ text: String, scale: Int = 1) -> Int { max(0, text.count * 6 * scale - scale) }
}

/// Classic 5 × 7 pixel font (uppercase, digits, a few symbols). Unknown characters are blank.
enum PixelFont {
    /// Lowercase falls back to uppercase except where the PET's screen shows a real lowercase
    /// glyph ("MHz").
    static func glyph(_ character: Character) -> [UInt8] {
        glyphs[character] ?? glyphs[Character(character.uppercased())] ?? Array(repeating: 0, count: 7)
    }

    /// 3 × 5 glyphs for labels that must fit a 5-pixel row.
    static func tinyGlyph(_ character: Character) -> [UInt8] {
        ["L": [4, 4, 4, 4, 7], "R": [6, 5, 6, 5, 5]][character] ?? Array(repeating: 0, count: 5)
    }

    private static let glyphs: [Character: [UInt8]] = [
        "A": [14, 17, 17, 31, 17, 17, 17], "B": [30, 17, 17, 30, 17, 17, 30], "C": [14, 17, 16, 16, 16, 17, 14],
        "D": [30, 17, 17, 17, 17, 17, 30], "E": [31, 16, 16, 30, 16, 16, 31], "F": [31, 16, 16, 30, 16, 16, 16],
        "G": [14, 17, 16, 23, 17, 17, 15], "H": [17, 17, 17, 31, 17, 17, 17], "I": [14, 4, 4, 4, 4, 4, 14],
        "J": [7, 2, 2, 2, 2, 18, 12], "K": [17, 18, 20, 24, 20, 18, 17], "L": [16, 16, 16, 16, 16, 16, 31],
        "M": [17, 27, 21, 21, 17, 17, 17], "N": [17, 17, 25, 21, 19, 17, 17], "O": [14, 17, 17, 17, 17, 17, 14],
        "P": [30, 17, 17, 30, 16, 16, 16], "Q": [14, 17, 17, 17, 21, 18, 13], "R": [30, 17, 17, 30, 20, 18, 17],
        "S": [15, 16, 16, 14, 1, 1, 30], "T": [31, 4, 4, 4, 4, 4, 4], "U": [17, 17, 17, 17, 17, 17, 14],
        "V": [17, 17, 17, 17, 17, 10, 4], "W": [17, 17, 17, 21, 21, 21, 10], "X": [17, 17, 10, 4, 10, 17, 17],
        "Y": [17, 17, 10, 4, 4, 4, 4], "Z": [31, 1, 2, 4, 8, 16, 31],
        "0": [14, 17, 19, 21, 25, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14], "2": [14, 17, 1, 2, 4, 8, 31],
        "3": [31, 2, 4, 2, 1, 17, 14], "4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14],
        "6": [6, 8, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8], "8": [14, 17, 17, 14, 17, 17, 14],
        "9": [14, 17, 17, 15, 1, 2, 12],
        ".": [0, 0, 0, 0, 0, 12, 12], ",": [0, 0, 0, 0, 12, 4, 8], "-": [0, 0, 0, 31, 0, 0, 0],
        "+": [0, 4, 4, 31, 4, 4, 0], "=": [0, 0, 31, 0, 31, 0, 0], "%": [24, 25, 2, 4, 8, 19, 3],
        "/": [0, 1, 2, 4, 8, 16, 0], ":": [0, 12, 12, 0, 12, 12, 0], "?": [14, 17, 1, 2, 4, 0, 4],
        "(": [2, 4, 8, 8, 8, 4, 2], ")": [8, 4, 2, 2, 2, 4, 8], "'": [4, 4, 8, 0, 0, 0, 0],
        "·": [0, 0, 0, 12, 12, 0, 0], "*": [0, 4, 21, 14, 21, 4, 0], "!": [4, 4, 4, 4, 4, 0, 4],
        " ": [0, 0, 0, 0, 0, 0, 0], "z": [0, 0, 31, 2, 4, 8, 31],
    ]
}

/// Renders a `PixelFrame` as OLED pixels: black glass, cyan pixels with a faint glow
/// (colours and brightness from the panel palette).
struct PixelScreen: View {
    let frame: PixelFrame
    @Environment(\.panelPalette) private var palette

    var body: some View {
        let pixel = palette.oledText
        let glow = palette.glow(palette.oledText, 0.55)
        return Canvas { context, size in
            let cellW = size.width / CGFloat(PixelFrame.width)
            let cellH = size.height / CGFloat(PixelFrame.height)
            var lit = Path()
            for index in frame.lit {
                let x = index % PixelFrame.width, y = index / PixelFrame.width
                lit.addRect(CGRect(x: CGFloat(x) * cellW, y: CGFloat(y) * cellH, width: cellW * 0.92, height: cellH * 0.92))
            }
            context.addFilter(.shadow(color: glow, radius: 1.6))
            context.fill(lit, with: .color(pixel))
        }
        .background(palette.oledBackground)
    }
}
