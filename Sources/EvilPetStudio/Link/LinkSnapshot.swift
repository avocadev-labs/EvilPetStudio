import EvilPetCore
import Foundation

/// The panel as EVIL PET Link messages, keyed so each plug-in is sent only what changed.
/// Everything is computed here, from the same code the Panel tab uses, so the plug-in shows the
/// app's values, texts, LEDs and OLED pixels rather than re-deriving them.
@MainActor
enum LinkSnapshot {
    /// The app version, sent in every hello.
    static var hello: OSCMessage {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return OSCMessage(LinkProtocol.Address.hello, [.string(version)])
    }

    /// Parameters, knobs, panel state, keys and the OLED frame (the card is separate: `card`).
    static func messages(_ controller: StudioController) -> [String: OSCMessage] {
        var messages: [String: OSCMessage] = [:]
        for definition in ParameterRegistry.all {
            messages["param:\(definition.id.rawValue)"] = OSCMessage(LinkProtocol.Address.param, [
                .string(definition.id.rawValue), .int(Int32(controller.value(definition.id))),
                .string(controller.origin(definition.id).rawValue),
            ])
        }
        for (index, slot) in PanelLayout.allKnobs.enumerated() {
            messages["knob:\(index)"] = knob(index, slot, controller)
        }
        messages["panel"] = panel(controller)
        for (key, name) in [(PanelKey.record, "record"), (.bypass, "bypass"), (.play, "play")] {
            let indicator = controller.keyState(key).indicator
            messages["key:\(name)"] = OSCMessage(LinkProtocol.Address.keyState, [
                .string(name), .string(indicatorName(indicator)), .string(KeyStateIndicatorStyle.label(indicator)),
            ])
        }
        let oled = OLEDComposer(controller: controller, mode: .current, meter: .shared).frame
        messages["oled"] = OSCMessage(LinkProtocol.Address.oled, [.blob(oled.packed)])
        return messages
    }

    /// The SD slot line under SHIFT. Reads the volume's capacity, so call it at most once a second.
    static func card() -> OSCMessage {
        let monitor = CardMonitor.shared
        let detail = monitor.card.map { CardSettingsView.summary($0, monitor: monitor) } ?? ""
        return OSCMessage(LinkProtocol.Address.card, [.string(CardSlotView.title(monitor.resolution)), .string(detail)])
    }

    /// One knob as `KnobCell` draws it: active layer's value and position (with live modulation),
    /// the other layer's value, and the LED.
    private static func knob(_ index: Int, _ slot: KnobSlot, _ controller: StudioController) -> OSCMessage {
        let shift = controller.shiftActive
        let active = slot.parameter(shift: shift, lfo: controller.lfoSelection)
        let other = slot.parameter(shift: !shift, lfo: controller.lfoSelection)
        let displayed = controller.displayValue(active)
        let activeText = ValueCodec.display(controller.value(active), for: ParameterRegistry.definition(active))
        let otherText = (shift ? "" : "/") + ValueCodec.display(controller.value(other), for: ParameterRegistry.definition(other))
        let led: String
        let level: Float
        if slot.id == PanelLayout.lfoSpeedSlotID {
            led = "lfo"
            level = Float(ValueCodec.normalized(displayed))
        } else {
            led = ledName(ModulationIndicator.of(slot, in: controller.softwareLFOs[controller.selectedSoftwareLFO]))
            level = 1
        }
        return OSCMessage(LinkProtocol.Address.knob, [
            .int(Int32(index)), .string(active.rawValue), .string(other.rawValue), .int(Int32(displayed)),
            .string(activeText), .string(otherText), .string(led), .float(level), .string(controller.origin(active).rawValue),
        ])
    }

    private static func panel(_ controller: StudioController) -> OSCMessage {
        OSCMessage(LinkProtocol.Address.panel, [
            .string(hardwareName(controller.presence.hardwareStatus)),
            .int(controller.shiftActive ? 1 : 0),
            .int(Int32(controller.lfoSelection.rawValue)),
            .int(Int32(controller.hardwareLFOSeen?.rawValue ?? 0)),
            .int(controller.canUndoFunction ? 1 : 0),
            .int(Int32(controller.programIndex + 1)),
            .string(controller.functionStatus ?? ""),
        ])
    }

    private static func hardwareName(_ status: ConnectionPresence.HardwareStatus) -> String {
        switch status {
        case .connected: return "connected"
        case .unverified: return "unverified"
        case .disconnected: return "disconnected"
        }
    }

    private static func ledName(_ indicator: ModulationIndicator) -> String {
        switch indicator {
        case .none: return "none"
        case .primary: return "primary"
        case .secondary: return "secondary"
        case .both: return "both"
        }
    }

    private static func indicatorName(_ indicator: KeyIndicator) -> String {
        switch indicator {
        case .confirmedOn: return "confirmedOn"
        case .confirmedOff: return "confirmedOff"
        case .unconfirmed(let on): return on ? "unconfirmedOn" : "unconfirmedOff"
        case .unknown: return "unknown"
        }
    }
}
