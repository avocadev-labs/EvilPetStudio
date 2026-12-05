/// One control-surface row: a primary parameter and, when it shares a knob, its SHIFT layer.
public struct SurfaceRow: Sendable, Hashable, Identifiable {
    public let primary: ParameterID
    public let shift: ParameterID?
    public var id: ParameterID { primary }
}

/// A titled section of the always-visible control surface.
public struct SurfaceSection: Sendable, Hashable, Identifiable {
    public let title: String
    public let rows: [SurfaceRow]
    public var id: String { title }

    public var parameters: [ParameterID] { rows.flatMap { [$0.primary] + ($0.shift.map { [$0] } ?? []) } }
}

/// Layout of the Surface page: every registered parameter appears exactly once.
public enum SurfaceLayout {
    private static func row(_ primary: ParameterID, _ shift: ParameterID? = nil) -> SurfaceRow {
        SurfaceRow(primary: primary, shift: shift)
    }

    public static let sections: [SurfaceSection] = [
        SurfaceSection(title: "Grains", rows: [
            row(.position, .spread), row(.size, .cloud), row(.pitch, .detune), row(.grains, .shape),
            row(.mix, .volume), row(.grainsVolume),
        ]),
        SurfaceSection(title: "Saturation", rows: [row(.saturator, .diffuse), row(.saturatorType)]),
        SurfaceSection(title: "Filter", rows: [
            row(.filterFrequency, .filterResonance), row(.filterType), row(.envelopeFilterModulation),
        ]),
        SurfaceSection(title: "ADSR", rows: [row(.attack, .sustain), row(.release, .decay)]),
        SurfaceSection(title: "Reverb", rows: [row(.reverbAmount, .reverbShimmer), row(.reverbTail, .reverbTone), row(.reverbType)]),
        SurfaceSection(title: "Overtone", rows: [row(.overtoneVolume), row(.overtoneType)]),
        SurfaceSection(title: "LFO 1", rows: [row(.lfo1Speed, .lfo1Type)]),
        SurfaceSection(title: "LFO 2", rows: [row(.lfo2Speed, .lfo2Type)]),
        SurfaceSection(title: "LFO 3", rows: [row(.lfo3Speed, .lfo3Type)]),
        SurfaceSection(title: "Performance", rows: [
            row(.playEnable), row(.recordEnable), row(.bypassEnable),
            row(.expression), row(.sustainPedal), row(.mpeTimbre), row(.overdub),
        ]),
        SurfaceSection(title: "Undocumented (fw-verified, opt-in)", rows: [row(.radioTune)]),
    ]
}
