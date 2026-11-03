import EvilPetCore

/// The OLED's bottom strip: horizontal L and R meters under the main content, in the same cyan
/// pixels. Rows 50–62 (row 63 sits under the bezel); content above ends at `contentBottom`.
///
///     row 50      · · · · · · · · · · · · · · · ·   dotted separator
///     rows 52–56  L ▮▮ ▮▮ ▮▮ ▮▮ ▮▮      ▮          bar rows 53–55, peak-hold column
///     row 57        ·        ·     ·   ·  ·  ·     scale: −40 −20 −10 −6 −3 0 dBFS
///     rows 58–62  R ▮▮ ▮▮ ▮▮              ▮        bar rows 59–61
///
/// Clipping inverts that channel's label (lit box, dark letter) for the clip-hold time.
/// Inactive (no live input): only a sparse dotted baseline, so it can never be mistaken for audio.
enum OLEDMeterStrip {
    static let contentBottom = 48
    private static let separatorRow = 50
    private static let barX = 7
    private static let barWidth = PixelFrame.width - barX
    private static let scaleRow = 57
    private static let scaleMarks: [Double] = [-40, -20, -10, -6, -3, 0]
    /// Glyph top row per channel; the 3-pixel bar sits one row lower.
    private static let channelRows: [(label: Character, top: Int)] = [("L", 52), ("R", 58)]

    static func draw(_ reading: StereoReading, into frame: inout PixelFrame) {
        for x in stride(from: 0, to: PixelFrame.width, by: 2) { frame.set(x, separatorRow) }
        for mark in scaleMarks { frame.set(barX + max(0, MeterScale.pixels(mark, width: barWidth) - 1), scaleRow) }
        for (row, channel) in zip(channelRows, [reading.left, reading.right]) {
            drawLabel(row.label, top: row.top, clipping: reading.active && channel.clipping, into: &frame)
            let barTop = row.top + 1
            guard reading.active else {
                for x in stride(from: barX, to: PixelFrame.width, by: 4) { frame.set(x, barTop + 1) }
                continue
            }
            // Segmented bar (2 lit, 1 dark), like the hardware's pixel graphics.
            let lit = MeterScale.pixels(channel.levelDB, width: barWidth)
            for offset in 0..<lit where offset % 3 != 2 { frame.vLine(barX + offset, barTop, barTop + 2) }
            let hold = MeterScale.pixels(channel.peakHoldDB, width: barWidth)
            if hold > 0 { frame.fill(barX + max(0, hold - 2), barTop, 2, 3) }
        }
    }

    private static func drawLabel(_ label: Character, top: Int, clipping: Bool, into frame: inout PixelFrame) {
        guard clipping else { return frame.tinyGlyph(label, 1, top) }
        frame.fill(0, top, 5, 5)
        frame.tinyGlyph(label, 1, top, lit: false)
    }
}
