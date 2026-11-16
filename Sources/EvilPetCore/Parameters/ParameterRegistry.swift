/// Central registry of every EVIL PET MIDI parameter: the single source of truth for CC
/// numbers, ranges, enum bands and provenance. Everything else (UI, presets, MIDI routing,
/// tests) derives from this table.
///
/// Sources: official manual "MIDI IMPLEMENTATION CHART" (pp. 28–30) and the firmware
/// release notes shipped in Evil_update.zip (v1.63), cross-checked against the fw 1.63 CC
/// handler by disassembly (CC table at 0xC00AEBF8, see docs/MIDI_IMPLEMENTATION.md).
public enum ParameterRegistry {
    public static let all: [ParameterDefinition] = grains + saturation + envelope + filter
        + lfo + overtone + reverb + additional + undocumented

    private static let byID: [ParameterID: ParameterDefinition] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private static let byCC: [UInt8: ParameterDefinition] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.cc, $0) })

    /// Looks up a definition. Every `ParameterID` has exactly one entry (enforced by tests).
    public static func definition(_ id: ParameterID) -> ParameterDefinition {
        guard let definition = byID[id] else { preconditionFailure("unregistered parameter \(id)") }
        return definition
    }

    /// Returns the parameter bound to a CC number, or nil for CCs the EVIL PET ignores.
    public static func definition(forCC cc: UInt8) -> ParameterDefinition? { byCC[cc] }

    public static func parameters(in group: ParameterGroup) -> [ParameterDefinition] {
        all.filter { $0.group == group }
    }

    // MARK: - Enum bands
    //
    // Ranges are the compare ladders in the fw 1.63 CC handler (0xC0036D52…0xC0037222); send
    // values are the device's own CC transmit tables (0xC00AEBD4…), so the app sends exactly
    // what the hardware sends. Where the manual chart differs, the difference is noted.

    /// Manual: BAND PASS 78…102, COMB 103…127; firmware breaks at 103/104.
    public static let filterTypes: [DiscreteBand] = [
        DiscreteBand("Multimode", 0...25, send: 10), DiscreteBand("Low Pass", 26...51, send: 38),
        DiscreteBand("High Pass", 52...77, send: 64), DiscreteBand("Band Pass", 78...103, send: 90),
        DiscreteBand("Comb", 104...127, send: 114),
    ]

    /// Manual prints "0…8 = SIN, 19…37 = TRI"; firmware folds 9…18 into the TRI band.
    /// (midi.guide's "56…63 = SQUARE" is a transcription error; firmware uses 56…73.)
    public static let lfoTypes: [DiscreteBand] = [
        DiscreteBand("Sine", 0...8, send: 4), DiscreteBand("Triangle", 9...37, send: 28),
        DiscreteBand("Saw", 38...55, send: 46), DiscreteBand("Square", 56...73, send: 64),
        DiscreteBand("Stepped Random", 74...91, send: 82),
        DiscreteBand("Fluctuating Random", 92...109, send: 100),
        DiscreteBand("Envelope Follower", 110...127, send: 118),
    ]

    /// Manual lists six types with FLANGER 107…127; fw v1.48+ adds BINAURAL at 118…127.
    public static let saturatorTypes: [DiscreteBand] = [
        DiscreteBand("Chorus", 0...21, send: 10), DiscreteBand("Feedback", 22...43, send: 32),
        DiscreteBand("Distortion", 44...64, send: 54), DiscreteBand("Sample Rate Reducer", 65...85, send: 75),
        DiscreteBand("Bit Crusher", 86...106, send: 96), DiscreteBand("Flanger", 107...117, send: 112),
        DiscreteBand("Binaural", 118...127, send: 123),
    ]

    /// Manual: SAW 78…102, SQUARE 103…127; firmware breaks at 103/104.
    public static let overtoneTypes: [DiscreteBand] = [
        DiscreteBand("None", 0...25, send: 12), DiscreteBand("Sine", 26...51, send: 38),
        DiscreteBand("Triangle", 52...77, send: 64), DiscreteBand("Saw", 78...103, send: 90),
        DiscreteBand("Square", 104...127, send: 112),
    ]

    public static let reverbTypes: [DiscreteBand] = [
        DiscreteBand("Plate L", 0...31, send: 16), DiscreteBand("Reverse", 32...63, send: 48),
        DiscreteBand("Room", 64...95, send: 80), DiscreteBand("Plate S", 96...127, send: 112),
    ]

    // MARK: - Table

    private static func param(
        _ id: ParameterID, _ name: String, cc: UInt8, _ group: ParameterGroup,
        _ kind: ParameterKind = .continuous, provenance: Provenance = .manualChart,
        default defaultValue: UInt8? = nil, panel: String? = nil, note: String? = nil
    ) -> ParameterDefinition {
        let neutral: UInt8
        switch kind {
        case .bipolar: neutral = 64
        case .volumePercent: neutral = 100
        case .discrete(let bands): neutral = bands[0].sendValue
        default: neutral = 0
        }
        return ParameterDefinition(
            id: id, name: name, cc: cc, group: group, kind: kind, provenance: provenance,
            defaultValue: defaultValue ?? neutral, panelLabel: panel, note: note)
    }

    private static let grains: [ParameterDefinition] = [
        param(.position, "Position", cc: 49, .grains, panel: "POSITION"),
        param(.spread, "Spread", cc: 42, .grains, panel: "/spread*"),
        param(.size, "Size", cc: 50, .grains, .bipolar(low: "reverse", high: "forward"), panel: "SIZE"),
        param(.cloud, "Cloud", cc: 43, .grains, panel: "/cloud*"),
        param(.pitch, "Pitch", cc: 44, .grains, .bipolar(low: "-2oct", high: "+2oct"), panel: "PITCH",
              note: "Span follows the device PITCH RANGE setting (1, 2 or 3 octaves; ±2 by default)."),
        param(.detune, "Detune", cc: 45, .grains, panel: "/detune*"),
        param(.grains, "Grains", cc: 46, .grains, .bipolar(low: "random", high: "constant"), panel: "GRAINS",
              note: "Bipolar in DUAL grain mode (device default)."),
        param(.shape, "Shape", cc: 47, .grains, panel: "/shape*"),
        param(.mix, "Mix", cc: 40, .grains, .bipolar(low: "source", high: "grains"), panel: "MIX",
              note: "0 = source, 127 = grains."),
        param(.grainsVolume, "Grains Volume", cc: 11, .grains, default: 127,
              note: "MIDI only: no physical knob reaches this parameter."),
    ]

    private static let saturation: [ParameterDefinition] = [
        param(.saturator, "Saturator", cc: 39, .saturation, panel: "SATURATOR"),
        param(.diffuse, "Diffuse", cc: 41, .saturation, panel: "/diffuse*"),
        param(.saturatorType, "Saturator Type", cc: 84, .saturation, .discrete(saturatorTypes),
              note: "Menu changes of this type are not transmitted by the device, so the app cannot read it back."),
    ]

    private static let envelope: [ParameterDefinition] = [
        param(.attack, "Attack", cc: 73, .envelope, panel: "ATTACK"),
        param(.decay, "Decay", cc: 75, .envelope, panel: "/decay*"),
        param(.sustain, "Sustain", cc: 79, .envelope, default: 127, panel: "/sustain*"),
        param(.release, "Release", cc: 72, .envelope, panel: "RELEASE"),
    ]

    private static let filter: [ParameterDefinition] = [
        param(.filterFrequency, "Frequency", cc: 70, .filter, default: 127, panel: "FILTER"),
        param(.filterResonance, "Resonance", cc: 71, .filter, panel: "/reso*"),
        param(.filterType, "Filter Type", cc: 80, .filter, .discrete(filterTypes),
              note: "Menu changes of this type are not transmitted by the device."),
        param(.envelopeFilterModulation, "Envelope → Filter", cc: 96, .filter, .bipolar(low: "-100%", high: "+100%"), default: 64,
              note: "Manual: 0…127 = 0…100 %. fw 1.63 code stores −100 + 200·v/127, so 64 ≈ no modulation."),
    ]

    private static let lfo: [ParameterDefinition] = [
        param(.lfo1Speed, "LFO 1 Speed", cc: 76, .lfo, default: 64, panel: "LFO SPEED"),
        param(.lfo1Type, "LFO 1 Type", cc: 81, .lfo, .discrete(lfoTypes), panel: "/type*"),
        param(.lfo2Speed, "LFO 2 Speed", cc: 77, .lfo, default: 64, panel: "LFO SPEED"),
        param(.lfo2Type, "LFO 2 Type", cc: 82, .lfo, .discrete(lfoTypes), panel: "/type*"),
        param(.lfo3Speed, "LFO 3 Speed", cc: 78, .lfo, default: 64, panel: "LFO SPEED"),
        param(.lfo3Type, "LFO 3 Type", cc: 83, .lfo, .discrete(lfoTypes), panel: "/type*"),
    ]

    private static let overtone: [ParameterDefinition] = [
        param(.overtoneVolume, "Overtone Volume", cc: 85, .overtone, note: "0…127 = 0…100 %."),
        param(.overtoneType, "Overtone Type", cc: 86, .overtone, .discrete(overtoneTypes)),
    ]

    private static let reverb: [ParameterDefinition] = [
        param(.reverbAmount, "Amount", cc: 91, .reverb, panel: "REVERB"),
        param(.reverbShimmer, "Shimmer", cc: 94, .reverb, panel: "/shimmer*"),
        param(.reverbTail, "Tail", cc: 93, .reverb, panel: "TAIL"),
        param(.reverbTone, "Tone", cc: 92, .reverb, default: 64, panel: "/tone*"),
        param(.reverbType, "Reverb Type", cc: 95, .reverb, .discrete(reverbTypes),
              note: "Menu changes of this type are not transmitted by the device."),
    ]

    private static let additional: [ParameterDefinition] = [
        param(.volume, "Volume", cc: 7, .additional, .volumePercent, panel: "/volume*",
              note: "0 = silence, 100 = 100 %. Global, not per preset (fw v1.29+)."),
        param(.expression, "Expression", cc: 1, .additional,
              note: "Same as moving the expression pedal morph. The device sends CC1 when its pedal moves."),
        param(.recordEnable, "Record Enable", cc: 69, .additional, .toggle, note: "Same as the RECORD key."),
        param(.sustainPedal, "Sustain Pedal", cc: 64, .additional, .toggle, note: "Holds MIDI-played voices."),
        param(.mpeTimbre, "MPE Timbre", cc: 74, .additional,
              note: "MPE slide (Y axis), per voice. Goes to the voice engine, not a knob; destination is set in the device MIDI menu."),
        param(.overdub, "Buffer Overdub", cc: 87, .additional, provenance: .firmwareCode(version: "1.63"),
              note: "Release notes v1.56; fw code maps 0…127 to 0…100 % of the old buffer kept on overdub."),
    ]

    private static let undocumented: [ParameterDefinition] = [
        // CC58 / CC59 are in the official manual chart (PLAY ENABLE / BYPASS ENABLE, 0…63 = OFF,
        // 64…127 = ON) and unchanged in the fw 1.72 CC map. Kept here, in this order, so the
        // plug-in registry generator's row order stays stable.
        param(.playEnable, "Play (CC58)", cc: 58, .additional, .toggle,
              note: "Manual chart: PLAY ENABLE, 0…63 = OFF, 64…127 = ON. The PLAY key sends it unless Setup selects MIDI Start/Stop (fw 1.72+)."),
        param(.bypassEnable, "Bypass (CC59)", cc: 59, .additional, .toggle,
              note: "Manual chart: BYPASS ENABLE, 0…63 = OFF, 64…127 = ON."),
        param(.radioTune, "Radio Tune (CC97)", cc: 97, .undocumented, provenance: .firmwareCode(version: "1.63"),
              note: "fw code: 76 + 32·v/127 MHz. Heard live only when INPUT SOURCE = RADIO."),
    ]
}
