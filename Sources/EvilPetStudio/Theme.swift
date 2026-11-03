import EvilPetCore
import SwiftUI

/// Colours and sizes sampled from the reference photo (docs/reference-panel.jpg).
enum Theme {
    /// Coral-pink powder-coat, sampled from the product photo.
    /// Panel colours at full power; the panel itself reads `PanelPalette` from the environment.
    static let enclosure = PanelPalette.connected.enclosure
    static let enclosureEdge = PanelPalette.connected.enclosureEdge
    static let ink = PanelPalette.connected.ink
    static let ledBlue = Color(hex: 0x3478FF)
    static let ledRed = Color(red: 1.0, green: 0.16, blue: 0.20)
    static let ledPink = Color(red: 1.0, green: 0.35, blue: 0.85)
    static let ledWhite = Color(red: 0.95, green: 0.93, blue: 1.0)

    /// LED colours of LFO 1/2/3 (manual: blue, red, pink).
    static func lfoColor(_ lfo: LFOSelection) -> Color {
        switch lfo {
        case .lfo1: return ledBlue
        case .lfo2: return ledRed
        case .lfo3: return ledPink
        }
    }

    /// Marker colour for a value's origin.
    static func originColor(_ origin: ValueOrigin) -> Color {
        switch origin {
        case .unknown: return .gray.opacity(0.5)
        case .app: return .orange
        case .hardware: return .green
        }
    }

    static func originHelp(_ origin: ValueOrigin) -> String {
        switch origin {
        case .unknown: return "Unknown: not sent or received this session; the device may differ."
        case .app: return "Sent by the app: the device follows it until its knob is moved."
        case .hardware: return "Reported by the device's knob."
        }
    }
}
