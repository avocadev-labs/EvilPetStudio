/// A named sub-range of a discrete CC (e.g. CC80 26…51 = LOW PASS).
public struct DiscreteBand: Sendable, Hashable {
    public let name: String
    /// Inclusive CC range documented for this option.
    public let range: ClosedRange<UInt8>
    /// Value transmitted when the option is chosen. Chosen inside the range so that it stays
    /// valid under every plausible reading of ambiguous documentation.
    public let sendValue: UInt8

    public init(_ name: String, _ range: ClosedRange<UInt8>, send: UInt8? = nil) {
        self.name = name
        self.range = range
        self.sendValue = send ?? UInt8((Int(range.lowerBound) + Int(range.upperBound)) / 2)
    }
}

/// How a parameter's 0…127 value is interpreted and displayed.
public enum ParameterKind: Sendable, Hashable {
    /// Plain 0…127 amount shown as a percentage.
    case continuous
    /// Centre-detented amount, shown −100…+100 with the panel's end labels.
    case bipolar(low: String, high: String)
    /// CC7: the chart documents 100 = 100 %, so the value reads directly as percent.
    case volumePercent
    /// 0…63 = OFF, 64…127 = ON.
    case toggle
    /// Enumerated option chosen by CC range.
    case discrete([DiscreteBand])
}

/// Where a parameter's MIDI behaviour is documented. Drives UI warnings and gating.
public enum Provenance: Sendable, Hashable {
    /// Official manual MIDI implementation chart (pages 28–30).
    case manualChart
    /// Not in the manual, but handled by the CC handler of this firmware version (verified by
    /// disassembly, not yet on hardware).
    case firmwareCode(version: String)

    public var isManualDocumented: Bool { self == .manualChart }
}

/// Panel section, used for grouping in lists and in randomizer/morph selections.
public enum ParameterGroup: String, CaseIterable, Sendable, Codable {
    case grains = "Grains"
    case saturation = "Saturation"
    case envelope = "ADSR"
    case filter = "Filter"
    case lfo = "LFO"
    case overtone = "Overtone"
    case reverb = "Reverb"
    case additional = "Performance"
    case undocumented = "Undocumented (fw-verified)"
}

/// Everything the app knows about one controllable parameter.
public struct ParameterDefinition: Sendable, Identifiable, Hashable {
    public let id: ParameterID
    public let name: String
    public let cc: UInt8
    public let group: ParameterGroup
    public let kind: ParameterKind
    public let provenance: Provenance
    /// Value used for "reset" gestures. The device's real defaults are not published, so this
    /// is the musically neutral position (centre for bipolar knobs).
    public let defaultValue: UInt8
    /// Panel label when the parameter lives on a physical knob, e.g. "POSITION" or "/spread*".
    public let panelLabel: String?
    /// Extra documentation shown in the inspector.
    public let note: String?

    public var isDiscrete: Bool {
        if case .discrete = kind { return true }
        return false
    }

    public var isToggle: Bool { kind == .toggle }

    /// True for parameters whose values can be smoothly interpolated (morph, ramps).
    public var isContinuous: Bool { !isDiscrete && !isToggle }

    public var bands: [DiscreteBand] {
        if case .discrete(let bands) = kind { return bands }
        return []
    }
}
