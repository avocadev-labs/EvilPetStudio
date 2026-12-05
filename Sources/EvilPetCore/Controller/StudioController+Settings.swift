import Foundation

/// Drives the encoder's software Settings menu. Navigation and value changes are app-side; only
/// the MIDI-backed rows reach the device, over their verified CCs.
extension StudioController {
    public func openSettings() {
        settingsIndex = 0
        settingsMenuOpen = true
    }

    public func closeSettings() { settingsMenuOpen = false }

    /// Encoder rotation while the menu is open moves the highlight (clamped, no wrap).
    public func navigateSettings(_ delta: Int) {
        guard settingsMenuOpen else { return }
        settingsIndex = min(max(settingsIndex + delta, 0), DeviceSettings.all.count - 1)
    }

    /// Encoder push while the menu is open enters/advances the highlighted row.
    public func activateSetting() {
        guard settingsMenuOpen, settingsIndex < DeviceSettings.all.count else { return }
        advanceSetting(DeviceSettings.all[settingsIndex])
    }

    /// Advances an enum/toggle setting to its next value and sends the CC; value and hardware-only
    /// rows do nothing on push (value rows are edited by their slider).
    public func advanceSetting(_ setting: DeviceSetting) {
        switch setting.control {
        case .midiEnum(let id):
            let definition = ParameterRegistry.definition(id)
            guard case .discrete(let bands) = definition.kind, !bands.isEmpty else { return }
            let current = ValueCodec.band(for: state.value(id), in: bands).index
            setValue(id, bands[(current + 1) % bands.count].sendValue)
        case .midiToggle(let id):
            if let key = PanelKey.key(for: id) { activate(key) } else { setValue(id, ValueCodec.isOn(state.value(id)) ? 0 : 127) }
        case .midiValue, .hardwareOnly:
            break
        }
    }
}
