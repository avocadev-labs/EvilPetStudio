import EvilPetCore
import SwiftUI

/// The card browser's colours and type, taken from the panel: pink enclosure with black legends,
/// and the OLED's cyan-on-black for anything that lists or shows card contents.
enum CardStyle {
    static let pink = PanelPalette.connected.enclosure
    static let pinkEdge = PanelPalette.connected.enclosureEdge
    static let ink = PanelPalette.connected.ink
    static let oled = PanelPalette.connected.oledBackground
    static let cyan = PanelPalette.connected.oledText
    static let amber = Color(hex: 0xFFC14D)
    static let red = Color(hex: 0xFF5A6E)

    /// Panel legend type: heavy italic, as printed on the PET.
    static func legend(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).italic() }
    /// OLED text.
    static func screen(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }

    static func color(_ level: WAVCompatibility.Level) -> Color {
        switch level {
        case .native: return cyan
        case .loads: return amber
        case .unsupported: return red
        }
    }
}

/// The PET's full-screen waveform view, as on the hardware: mirrored bars on a comb, corner
/// brackets around the buffer, the timeline with its ticks below, and the playhead.
enum WaveformScreen {
    /// - Parameters:
    ///   - peaks: one peak per column (0…1); nil while loading, empty when it cannot be decoded.
    ///   - progress: playhead position 0…1 while auditioning.
    static func frame(peaks: [Float]?, progress: Double?) -> PixelFrame {
        var frame = PixelFrame()
        let left = 2, top = 2, bottom = 46, centre = 24, amplitude = 20
        guard let peaks, !peaks.isEmpty else {
            let text = peaks == nil ? "LOADING" : "NO PREVIEW"
            frame.text(text, (PixelFrame.width - PixelFrame.textWidth(text)) / 2, 20)
            return frame
        }
        for (column, peak) in peaks.enumerated() {
            let x = left + column
            let height = Int((Float(amplitude) * peak).rounded())
            if height > 0, column % 2 == 0 { frame.vLine(x, centre - height, centre + height) } else { frame.set(x, centre) }
        }
        let right = left + peaks.count - 1
        for (x, dx) in [(left - 1, 1), (right + 1, -1)] {
            frame.hLine(x, x + 5 * dx, top - 1); frame.vLine(x, top - 1, top + 4)
            frame.hLine(x, x + 5 * dx, bottom + 1); frame.vLine(x, bottom - 4, bottom + 1)
        }
        let timeline = 56
        frame.hLine(left, right, timeline)
        for fraction in [0, 0.25, 0.5, 0.75, 1.0] {
            let x = left + Int(Double(right - left) * fraction)
            frame.vLine(x, timeline - 3, timeline + 3)
        }
        if let progress {
            let x = left + Int(Double(right - left) * min(max(progress, 0), 1))
            for y in stride(from: top, through: bottom, by: 2) { frame.set(x, y) }
            frame.triangleUp(x, timeline + 2, size: 4)
        }
        return frame
    }
}

/// A 128 × 64 OLED screen at any size, bezel as on the panel.
struct CardOLEDScreen: View {
    let frame: PixelFrame
    var width: CGFloat = 256

    var body: some View {
        PixelScreen(frame: frame)
            .frame(width: width, height: width / 2)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(white: 0.25), lineWidth: 3))
            .environment(\.panelPalette, .connected)
    }
}

/// Small white key, like the panel's function keys, for header actions.
struct PetKeyButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CardStyle.legend(9))
            .foregroundStyle(CardStyle.ink.opacity(enabled ? 1 : 0.4))
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(white: configuration.isPressed ? 0.78 : 0.95), Color(white: configuration.isPressed ? 0.7 : 0.84)],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(configuration.isPressed ? 0.1 : 0.3), radius: 1, y: configuration.isPressed ? 0 : 1))
    }
}

/// Outlined cyan control drawn on the OLED glass; inverts when pressed or on.
struct OLEDButtonStyle: ButtonStyle {
    var on = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let filled = on || configuration.isPressed
        return configuration.label
            .font(CardStyle.screen(10, weight: .bold))
            .foregroundStyle(filled ? CardStyle.oled : CardStyle.cyan.opacity(enabled ? 1 : 0.35))
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 2).fill(filled ? CardStyle.cyan : .clear))
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(CardStyle.cyan.opacity(enabled ? 0.8 : 0.3), lineWidth: 1))
            .contentShape(Rectangle())
    }
}
