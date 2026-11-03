import EvilPetCore
import SwiftUI

/// The hardware panel's colours: full colour while the USB-MIDI adapter is available in CoreMIDI,
/// powered-off grey when it is not. Whether the PET itself has been heard (UNVERIFIED) is shown
/// separately as a tag and never fades the panel. `PanelView` hands the palette down the environment; every panel component
/// (enclosure, labels, knobs, keys, LEDs, OLED) draws from it, so a state change is one switch.
/// Metal and grip are multipliers on the knobs' grey gradients, which keeps their texture.
struct PanelPalette: Equatable {
    var enclosure: Color
    var enclosureEdge: Color
    /// Printed legends, ticks and knob pointers.
    var ink: Color
    /// Scales the brushed-cap greys; 1 = connected silver (#C5C5C5).
    var metal: Double
    /// Scales the knurled-skirt greys; 1 = connected grip (#292929).
    var grip: Double
    var oledBackground: Color
    var oledText: Color
    var recordCap: Color
    /// Scales the white key greys; 1 = connected white buttons (#E5E5E5).
    var keyWhite: Double
    /// Multiplier on every LED's brightness and glow.
    var ledBrightness: Double
    /// When set, every LED is this flat grey with no glow (powered off).
    var ledOff: Color?

    /// Silver of the knob caps at full power; the reference for `metal`.
    private static let silver = 0xC5 / 255.0
    /// Grip of the knob skirts at full power; the reference for `grip`.
    private static let gripGrey = 0x29 / 255.0
    /// White of the keys at full power; the reference for `keyWhite`.
    private static let white = 0xE5 / 255.0

    static let connected = PanelPalette(
        enclosure: Color(hex: 0xF0AAA9), enclosureEdge: Color(hex: 0xE5A2A1), ink: Color(hex: 0x171717),
        metal: 1, grip: 1,
        oledBackground: Color(hex: 0x050708), oledText: Color(hex: 0x80EEFA),
        recordCap: Color(hex: 0xCB3037), keyWhite: 1,
        ledBrightness: 1, ledOff: nil)

    /// No USB-MIDI adapter: the instrument looks powered off.
    static let disconnected = PanelPalette(
        enclosure: Color(hex: 0x858585), enclosureEdge: Color(hex: 0x7F7F7F), ink: Color(hex: 0x414141),
        metal: (0x99 / 255.0) / silver, grip: (0x3A / 255.0) / gripGrey,
        oledBackground: Color(hex: 0x171717), oledText: Color(hex: 0x686868),
        recordCap: Color(hex: 0x737373), keyWhite: (0x9E / 255.0) / white,
        ledBrightness: 0, ledOff: Color(hex: 0x555555))

    /// Only adapter availability changes the colours; an unverified (quiet) PET stays in full colour.
    static func palette(for status: ConnectionPresence.HardwareStatus) -> PanelPalette {
        status == .disconnected ? .disconnected : .connected
    }

    /// A brushed-metal grey at this palette's power level.
    func metal(_ white: Double) -> Color { Color(white: min(white * metal, 1)) }

    /// A knurled-skirt grey at this palette's power level.
    func grip(_ white: Double) -> Color { Color(white: min(white * grip, 1)) }

    /// A white-key grey at this palette's power level.
    func key(_ white: Double) -> Color { Color(white: min(white * keyWhite, 1)) }

    /// The large white keycap colour.
    var keycap: Color { key(Self.white) }

    /// Glow (shadow) colour for a lit element; clear when powered off.
    func glow(_ color: Color, _ opacity: Double) -> Color {
        ledOff == nil ? color.opacity(opacity * ledBrightness) : .clear
    }

    /// An LED's colour at `level` (0…1): dimmed in UNVERIFIED, flat grey when powered off.
    func led(_ color: Color, level: Double = 1) -> Color {
        ledOff ?? color.opacity(level * ledBrightness)
    }

    /// Coloured panel text (the other layer's value, the SHIFT legend): grey when powered off,
    /// never dimmed like an LED so it stays readable.
    func printed(_ color: Color) -> Color { ledOff ?? color }

    /// Glow radius for an LED; none when powered off.
    func ledGlow(_ radius: CGFloat) -> CGFloat { radius * ledBrightness }
}

private struct PanelPaletteKey: EnvironmentKey { static let defaultValue = PanelPalette.connected }

extension EnvironmentValues {
    var panelPalette: PanelPalette {
        get { self[PanelPaletteKey.self] }
        set { self[PanelPaletteKey.self] = newValue }
    }
}

extension Color {
    /// sRGB colour from 0xRRGGBB.
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
