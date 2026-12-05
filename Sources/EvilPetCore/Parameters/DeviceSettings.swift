import Foundation

/// One row of the software Settings menu. The EVIL PET exposes no MIDI to open or navigate its own
/// menu, so this menu is software; each row states whether it reaches the hardware over MIDI.
public struct DeviceSetting: Identifiable, Sendable {
    public enum Control: Sendable {
        /// A discrete CC (filter / saturator / reverb / overtone type).
        case midiEnum(ParameterID)
        /// A continuous CC shown as a value.
        case midiValue(ParameterID)
        /// An on/off CC.
        case midiToggle(ParameterID)
        /// No MIDI exists for this; menu-only on the hardware.
        case hardwareOnly(note: String)
    }

    public let id: String
    public let title: String
    public let control: Control

    /// Whether changing this row sends MIDI to the device.
    public var isRemote: Bool {
        if case .hardwareOnly = control { return false }
        return true
    }
}

/// The Settings menu contents, following the EVIL PET manual's menu terminology. MIDI-controllable
/// rows map to verified CCs; the rest are labelled hardware-only.
public enum DeviceSettings {
    public static let all: [DeviceSetting] = [
        // --- Reachable over MIDI (verified CC map) ---
        DeviceSetting(id: "filterType", title: "Filter Type", control: .midiEnum(.filterType)),
        DeviceSetting(id: "saturatorType", title: "Saturator Type", control: .midiEnum(.saturatorType)),
        DeviceSetting(id: "reverbType", title: "Reverb Type", control: .midiEnum(.reverbType)),
        DeviceSetting(id: "overtoneType", title: "Synth Overtone", control: .midiEnum(.overtoneType)),
        DeviceSetting(id: "overtoneVolume", title: "Overtone Volume", control: .midiValue(.overtoneVolume)),
        DeviceSetting(id: "envFilter", title: "Envelope → Filter", control: .midiValue(.envelopeFilterModulation)),
        DeviceSetting(id: "overdub", title: "Buffer Overdub", control: .midiValue(.overdub)),
        DeviceSetting(id: "volume", title: "Out Volume", control: .midiValue(.volume)),
        DeviceSetting(id: "radio", title: "Radio Frequency", control: .midiValue(.radioTune)),
        DeviceSetting(id: "bypass", title: "Bypass", control: .midiToggle(.bypassEnable)),

        // --- Hardware only (no documented MIDI) ---
        DeviceSetting(id: "inputSource", title: "Input Source", control: .hardwareOnly(note: "MIC / LINE / RADIO — menu only, no MIDI.")),
        DeviceSetting(id: "lineChannel", title: "Line Input Channel",
                      control: .hardwareOnly(note: "LINE L / LINE R / L+R (fw 1.72+) — PET menu only, no MIDI. Look in INPUT SOURCE.")),
        DeviceSetting(id: "rxTransport", title: "RX Transport",
                      control: .hardwareOnly(note: "MIDI › RX TRANSPORT (fw 1.72+) — ON lets MIDI Start/Stop drive PLAY. Menu only.")),
        DeviceSetting(id: "inputGain", title: "Input Gain", control: .hardwareOnly(note: "−20…+20 dB — menu or SHIFT+encoder.")),
        DeviceSetting(id: "bypassMode", title: "Bypass Mode", control: .hardwareOnly(note: "TRUE / BUFFERED / TRAILS — menu only.")),
        DeviceSetting(id: "grainMode", title: "Grain Mode", control: .hardwareOnly(note: "DUAL / CONST / RANDOM / MIDI — menu only.")),
        DeviceSetting(id: "pitchRange", title: "Pitch Range", control: .hardwareOnly(note: "1 / 2 / 3 octaves — menu only.")),
        DeviceSetting(id: "pitchQuant", title: "Pitch Quantize", control: .hardwareOnly(note: "Scale quantize — menu only.")),
        DeviceSetting(id: "knobMode", title: "Knob Mode", control: .hardwareOnly(note: "Bipolar / regular — menu only.")),
        DeviceSetting(id: "minGrain", title: "Min Grains/Sec", control: .hardwareOnly(note: "Menu only.")),
        DeviceSetting(id: "autostart", title: "Autostart", control: .hardwareOnly(note: "OFF / PLAY / REC / PLAY+REC — menu only.")),
        DeviceSetting(id: "vuMeter", title: "VU Meter", control: .hardwareOnly(note: "Display option — menu only.")),
        DeviceSetting(id: "display", title: "Display", control: .hardwareOnly(note: "Screensaver, timeout, contrast — menu only.")),
    ]
}
