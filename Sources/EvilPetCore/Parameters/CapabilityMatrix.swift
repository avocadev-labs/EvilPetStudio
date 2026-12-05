/// How a device feature can be reached from the Mac.
public enum CapabilityStatus: String, CaseIterable, Sendable {
    /// A documented (or firmware-verified) MIDI message sets it directly.
    case midi = "Direct MIDI"
    /// Not a device parameter over MIDI, but the app can achieve the effect by generating or
    /// processing MIDI itself.
    case software = "Software-side"
    /// Only the device's own menus/keys, or a protocol that does not exist (no SysEx, no dump).
    case hardware = "Hardware only"
}

/// One row of the capability matrix.
public struct Capability: Identifiable, Sendable, Hashable {
    public let area: String
    public let feature: String
    public let status: CapabilityStatus
    /// How it is done, or why it cannot be.
    public let detail: String
    public var id: String { area + "/" + feature }
}

/// Every hardware menu setting and panel function, classified. Sources: manual chapters
/// MENU / MIDI / LFO & ENVELOPE FOLLOWER / SETTINGS / EFFECTS & OSC / INPUT SOURCE, the
/// release notes, and the fw 1.63 CC handler (which ignores SysEx and never dumps state).
public enum CapabilityMatrix {
    public static let all: [Capability] = lfo + midiMenu + effects + input + settings + presets + performance

    public static func rows(_ status: CapabilityStatus) -> [Capability] { all.filter { $0.status == status } }

    private static func row(_ area: String, _ feature: String, _ status: CapabilityStatus, _ detail: String) -> Capability {
        Capability(area: area, feature: feature, status: status, detail: detail)
    }

    private static let lfo: [Capability] = [
        row("LFO", "LFO 1/2/3 speed", .midi, "CC76 / CC77 / CC78."),
        row("LFO", "LFO 1/2/3 waveform", .midi, "CC81 / CC82 / CC83, seven types by CC range."),
        row("LFO", "LFO clock (internal / MIDI)", .hardware, "LFO menu only. Once set to MIDI, the app can supply MIDI clock (software-side)."),
        row("LFO", "LFO divider (/8 … 1/4)", .hardware, "LFO menu. Manual: when synced, the LFO SPEED knob selects divisions, so CC76–78 should too (untested)."),
        row("LFO", "LFO retrigger (OFF / ON / ONE)", .hardware, "LFO menu only. With retrig on, MIDI notes from the app restart the LFO."),
        row("LFO", "Envelope follower gain", .midi, "When an LFO type is ENV FOLLOWER its speed CC acts as follower gain (manual)."),
        row("LFO", "Envelope follower attack / release", .hardware, "LFO menu only."),
        row("LFO", "LFO → parameter assignments and depths", .hardware, "Set with LFO ASSIGN + knob; not reachable over MIDI. The app offers an editor-only software modulation route instead."),
        row("LFO", "App-generated modulation", .software, "The app can modulate any CC itself. A received CC replaces the knob value, device LFOs still add on top."),
        row("LFO", "Clear assignments (SHIFT+LFO SELECT)", .hardware, "No MIDI equivalent."),
        row("LFO", "Random modulation (SHIFT+RANDOM)", .hardware, "Device engine not reachable over MIDI. The app's RANDOM sends random CCs instead."),
    ]

    private static let midiMenu: [Capability] = [
        row("MIDI", "MIDI channel (ANY, 1…16)", .hardware, "Device menu. The app adapts instead: Identify detects the channel from a knob move."),
        row("MIDI", "MIDI THRU on/off", .hardware, "Device menu. The app's echo suppressor handles THRU = ON."),
        row("MIDI", "Receive CC / Send CC", .hardware, "Device menu. Both must be ON for two-way control (device default)."),
        row("MIDI", "MIDI / MPE mode", .hardware, "Device menu."),
        row("MIDI", "Pitch-bend range (MIDI / MPE)", .hardware, "Device menu. Pitch bend itself is sent over MIDI."),
        row("MIDI", "Pressure / velocity / timbre destinations", .hardware, "Device menu. Sending pressure, velocity and CC74 is MIDI."),
        row("MIDI", "MIDI clock input", .software, "Device receives clock (RX only); the app can be the clock source."),
        row("MIDI", "RX TRANSPORT on/off (fw 1.72+)", .hardware,
            "Device menu MIDI › RX TRANSPORT. Must be ON for MIDI Start/Stop to control playback (fw 1.72 release notes)."),
    ]

    private static let effects: [Capability] = [
        row("Effects & Osc", "Filter type", .midi, "CC80. Menu changes are not transmitted back by the device."),
        row("Effects & Osc", "Envelope → filter amount", .midi, "CC96."),
        row("Effects & Osc", "Filter pitch tracking", .hardware, "Menu only (fw v1.29+)."),
        row("Effects & Osc", "Reverb type", .midi, "CC95. Not transmitted back."),
        row("Effects & Osc", "Reverb for (grains / mix / send)", .hardware, "Menu only."),
        row("Effects & Osc", "Reverb pre-delay", .hardware, "Menu only."),
        row("Effects & Osc", "Saturator type (incl. Binaural)", .midi, "CC84. Binaural = 118…127 in fw 1.63 code. Not transmitted back."),
        row("Effects & Osc", "Chorus / flanger depth, rate, feedback", .hardware, "Menu only."),
        row("Effects & Osc", "Sample tune (semis / cents)", .hardware, "Menu only. The PITCH knob (CC44) is MIDI."),
        row("Effects & Osc", "Overtone waveform", .midi, "CC86."),
        row("Effects & Osc", "Overtone volume", .midi, "CC85."),
        row("Effects & Osc", "Overtone semis / cents", .hardware, "Menu only."),
    ]

    private static let input: [Capability] = [
        row("Input", "Input source (MIC / LINE / RADIO)", .hardware, "Menu only."),
        row("Input", "Line input channel (LINE L / LINE R / L+R, fw 1.72+)", .hardware,
            "Device menu only: the release notes name no MIDI for it, and the fw 1.72 CC map is unchanged from 1.63."),
        row("Input", "Input source / radio frequency per preset", .hardware, "Menu only."),
        row("Input", "Radio frequency", .midi, "CC97 (fw-verified, not in the manual; opt-in in Setup)."),
        row("Input", "Input gain (−20…+20 dB)", .hardware, "Menu or SHIFT+encoder."),
        row("Input", "VU meter", .hardware, "Menu only."),
    ]

    private static let settings: [Capability] = [
        row("Settings", "Output volume", .midi, "CC7 (global since fw v1.29)."),
        row("Settings", "Out gain (±12 dB)", .hardware, "Menu only (fw v1.59+)."),
        row("Settings", "Knob mode (JUMP / SNAP)", .hardware, "Menu only."),
        row("Settings", "Grain mode (DUAL / CONST / RANDOM / MIDI)", .hardware, "Menu only. In MIDI mode, grains follow clock the app can send."),
        row("Settings", "Minimum grains (0 / 0.5 / 1)", .hardware, "Global setting (fw v1.56+)."),
        row("Settings", "Pitch range (1 / 2 / 3 oct)", .hardware, "Menu only. It changes how CC44 scales."),
        row("Settings", "Pitch quantize", .hardware, "Menu only."),
        row("Settings", "Buffer size (1…600 s)", .hardware, "Menu only."),
        row("Settings", "Buffer overdub amount", .midi, "CC87 (release notes v1.56, fw-verified)."),
        row("Settings", "PLAY key latched / momentary", .software, "Device setting is menu-only; the app's PLAY key has its own latch."),
        row("Settings", "RECORD key latched / momentary", .software, "Device setting is menu-only; the app sends CC69 on/off as a latch."),
        row("Settings", "Autostart (OFF / PLAY / REC / PLAY+REC)", .hardware, "Menu only."),
        row("Settings", "Bypass mode (TRUE / BUFFERED / TRAILS)", .hardware, "Menu or SHIFT+BYPASS."),
        row("Settings", "Bypass on/off", .midi, "CC59 BYPASS ENABLE (manual chart: 0…63 = OFF, 64…127 = ON)."),
        row("Settings", "Anti-aliasing", .hardware, "Menu only."),
        row("Settings", "Display (screensaver, timeout, contrast…)", .hardware, "Menu only."),
        row("Settings", "Expression pedal morph setup", .hardware, "SHIFT+LFO ASSIGN menu. Driving the morph is CC1."),
        row("Settings", "To defaults / INIT preset", .software, "The app's INIT sends neutral default CCs (with undo). The editor's INIT is on CLEAR's right-click menu."),
    ]

    private static let presets: [Capability] = [
        row("Presets", "Load a device preset", .midi, "Program Change = file index in the folder of the last loaded preset (fw v1.56+)."),
        row("Presets", "Save / rename / delete device presets", .hardware, "Device only; no SysEx exists."),
        row("Presets", "Load / save WAV buffers", .hardware, "Device or SD card; audio cannot travel over MIDI."),
        row("Presets", "Read current device state", .hardware, "No state dump or SysEx. The app only knows what it sent or saw from knob moves."),
        row("Presets", "Computer-side parameter snapshots", .software, "The app stores and re-sends the CC state (snapshots, not .evl files)."),
        row("Presets", "Delete sample (hold CLEAR)", .hardware, "No MIDI equivalent."),
        row("Presets", "Random knobs (RANDOM)", .software, "The app can randomise and send CCs itself."),
    ]

    private static let performance: [Capability] = [
        row("Performance", "PLAY voice", .midi, "MIDI note 60 = PLAY key; other notes pitch the grains, up to 8 voices."),
        row("Performance", "PLAY latch state", .midi,
            "CC58 PLAY ENABLE (manual chart: 0…63 = OFF, 64…127 = ON). The app's PLAY sends it in the CC58 method."),
        row("Performance", "PLAY / STOP by MIDI Start / Stop (fw 1.72+)", .midi,
            "0xFA / 0xFC with MIDI › RX TRANSPORT = ON (fw 1.72 release notes). Continue (0xFB) is not documented. "
                + "Setup › PLAY sends selects this or CC58, never both."),
        row("Performance", "RECORD on/off", .midi, "CC69 RECORD ENABLE (manual chart: 0…63 = OFF, 64…127 = ON)."),
        row("Performance", "Record arm (SHIFT+RECORD)", .hardware, "No MIDI equivalent."),
        row("Performance", "Expression morph", .midi, "CC1."),
        row("Performance", "Sustain pedal", .midi, "CC64."),
        row("Performance", "All 24 knob parameters", .midi, "Both layers have CCs, and the device sends both layers when its knobs move."),
        row("Performance", "Grains volume", .midi, "CC11 (no physical knob)."),
    ]
}
