import EvilPetCore
import SwiftUI

/// Colours and sizes sampled from the reference photo (docs/reference-panel.jpg).
enum Theme {
    static let enclosure = Color(red: 0.95, green: 0.73, blue: 0.70)
    static let enclosureEdge = Color(red: 0.86, green: 0.62, blue: 0.60)
    static let ink = Color(red: 0.12, green: 0.10, blue: 0.12)
    static let ledBlue = Color(red: 0.18, green: 0.35, blue: 1.0)
    static let ledRed = Color(red: 1.0, green: 0.16, blue: 0.20)
    static let ledPink = Color(red: 1.0, green: 0.35, blue: 0.85)
    static let ledWhite = Color(red: 0.95, green: 0.93, blue: 1.0)
    static let oledText = Color(red: 0.82, green: 0.95, blue: 1.0)
    static let keycap = Color(red: 0.88, green: 0.88, blue: 0.86)
    static let recordCap = Color(red: 0.78, green: 0.13, blue: 0.13)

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
