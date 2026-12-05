import EvilPetCore
import SwiftUI

/// Colours and words for a PLAY / RECORD / BYPASS state, shared by the keycaps, the Control
/// Surface, the settings menu and the menu bar so every place says the same thing.
enum KeyStateIndicatorStyle {
    static let green = Color(red: 0.2, green: 0.85, blue: 0.35)
    static let gray = Color(white: 0.55)
    static let amber = Color(red: 1.0, green: 0.68, blue: 0.1)

    /// LED colour, or nil when the state is unknown (LED dark).
    static func color(_ indicator: KeyIndicator) -> Color? {
        switch indicator {
        case .confirmedOn: return green
        case .confirmedOff: return gray
        case .unconfirmed: return amber
        case .unknown: return nil
        }
    }

    /// Short label: "ON ✓", "OFF ✓", "ON?" (sent / aligned, unconfirmed) or "?".
    static func label(_ indicator: KeyIndicator) -> String {
        switch indicator {
        case .confirmedOn: return "ON ✓"
        case .confirmedOff: return "OFF ✓"
        case .unconfirmed(let on): return on ? "ON?" : "OFF?"
        case .unknown: return "?"
        }
    }

    /// Full explanation for tooltips.
    static func explanation(_ reading: KeyStateReading) -> String {
        let word: (Bool?) -> String = { $0.map { $0 ? "ON" : "OFF" } ?? "—" }
        let detail = "Requested: \(word(reading.requested)) · Device reported: \(word(reading.reported))."
        switch reading.indicator {
        case .confirmedOn, .confirmedOff:
            return "CONFIRMED \(word(reading.isOn)) by the EVIL PET itself (hardware press or preset load). \(detail)"
        case .unconfirmed(let on):
            let why = reading.basis == .aligned ? "you set it to match the hardware" : "the app sent it; the EVIL PET never acknowledges"
            return "INFERRED \(word(on)): \(why). Not confirmed. \(detail)"
        case .unknown:
            return "UNKNOWN: the EVIL PET cannot be queried; nothing sent or reported since launch / Resync. A click sends ON."
        }
    }
}

/// Compact state pill plus a click target, for places that are not keycaps.
struct KeyStateBadge: View {
    @EnvironmentObject private var controller: StudioController
    let key: PanelKey

    var body: some View {
        let reading = controller.keyState(key)
        HStack(spacing: 6) {
            Circle().fill(KeyStateIndicatorStyle.color(reading.indicator) ?? .clear)
                .overlay(Circle().stroke(Color.secondary.opacity(0.6), lineWidth: 1))
                .frame(width: 9, height: 9)
            Text(KeyStateIndicatorStyle.label(reading.indicator)).font(.caption.monospacedDigit())
            Button("Send \(reading.toggledTarget ? "ON" : "OFF")") { controller.activate(key) }
                .controlSize(.small)
        }
        .help(KeyStateIndicatorStyle.explanation(reading))
        .contextMenu { KeyStateMenu(key: key) }
    }
}

/// Manual alignment and explicit sends for one key. Alignment sends nothing.
struct KeyStateMenu: View {
    @EnvironmentObject private var controller: StudioController
    let key: PanelKey

    var body: some View {
        Button("EVIL PET shows ON (align, sends nothing)") { controller.align(key, on: true) }
        Button("EVIL PET shows OFF (align, sends nothing)") { controller.align(key, on: false) }
        Divider()
        Button("Send ON") { controller.send(key, on: true) }
        Button("Send OFF") { controller.send(key, on: false) }
    }
}
