/// Which of the three LFOs the LFO SPEED/type knob addresses. On the hardware LFO SELECT
/// picks this; over MIDI all three have their own CCs, so the app keeps its own selection.
public enum LFOSelection: Int, CaseIterable, Codable, Sendable {
    case lfo1 = 1, lfo2, lfo3

    public var speed: ParameterID { [ParameterID.lfo1Speed, .lfo2Speed, .lfo3Speed][rawValue - 1] }
    public var type: ParameterID { [ParameterID.lfo1Type, .lfo2Type, .lfo3Type][rawValue - 1] }

    public var next: LFOSelection { LFOSelection(rawValue: rawValue % 3 + 1) ?? .lfo1 }

    /// The LFO whose SPEED or TYPE parameter `id` is, if any.
    public static func owner(of id: ParameterID) -> LFOSelection? {
        allCases.first { $0.speed == id || $0.type == id }
    }
}

/// One physical knob: its primary parameter and its SHIFT (secondary, "/…*") parameter.
public struct KnobSlot: Sendable, Hashable, Identifiable {
    public let id: Int
    public let primaryLabel: String
    public let shiftLabel: String
    /// Optional legends printed at the knob's CCW/CW ends.
    public let endLabels: (low: String, high: String)?
    private let primaryID: ParameterID?
    private let shiftID: ParameterID?

    init(_ id: Int, _ primary: ParameterID?, _ shift: ParameterID?, _ primaryLabel: String,
         _ shiftLabel: String, ends: (String, String)? = nil) {
        self.id = id
        self.primaryID = primary
        self.shiftID = shift
        self.primaryLabel = primaryLabel
        self.shiftLabel = shiftLabel
        self.endLabels = ends.map { (low: $0.0, high: $0.1) }
    }

    /// Resolves the parameter for a layer; the LFO knob follows the LFO selection.
    public func parameter(shift: Bool, lfo: LFOSelection) -> ParameterID {
        if let id = shift ? shiftID : primaryID { return id }
        return shift ? lfo.type : lfo.speed
    }

    public static func == (lhs: KnobSlot, rhs: KnobSlot) -> Bool { lhs.id == rhs.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Front-panel arrangement, numbered as in the manual (knobs 7–18).
public enum PanelLayout {
    public static let topRow: [KnobSlot] = [
        KnobSlot(7, .position, .spread, "POSITION", "/spread*"),
        KnobSlot(8, .size, .cloud, "SIZE", "/cloud*", ends: ("reverse", "forward")),
        KnobSlot(9, .pitch, .detune, "PITCH", "/detune*", ends: ("-2oct", "+2oct")),
        KnobSlot(10, .grains, .shape, "GRAINS", "/shape*", ends: ("random", "constant")),
        KnobSlot(11, .saturator, .diffuse, "SATURATOR", "/diffuse*"),
        KnobSlot(12, .mix, .volume, "MIX", "/volume*", ends: ("source", "grains")),
    ]

    public static let bottomRow: [KnobSlot] = [
        KnobSlot(13, .attack, .sustain, "ATTACK", "/sustain*"),
        KnobSlot(14, .release, .decay, "RELEASE", "/decay*"),
        KnobSlot(15, .filterFrequency, .filterResonance, "FILTER", "/reso*"),
        KnobSlot(16, .reverbAmount, .reverbShimmer, "REVERB", "/shimmer*"),
        KnobSlot(17, .reverbTail, .reverbTone, "TAIL", "/tone*"),
        KnobSlot(18, nil, nil, "LFO SPEED", "/type*"),
    ]

    public static let allKnobs = topRow + bottomRow
    /// The LFO SPEED / type knob, whose parameters follow the selected LFO.
    public static let lfoSpeedSlotID = 18

    /// Bottom-row knob ids followed by a printed section divider on the panel.
    public static let dividerAfter: Set<Int> = [14, 15, 17]

    /// Parameters reachable from a panel knob (either layer, any LFO).
    public static var panelParameters: Set<ParameterID> {
        Set(allKnobs.flatMap { slot in
            LFOSelection.allCases.flatMap { [slot.parameter(shift: false, lfo: $0), slot.parameter(shift: true, lfo: $0)] }
        })
    }

    /// Sorts parameters in panel order: knobs left to right, top row first, a knob's primary before
    /// its SHIFT parameter. Parameters on no knob keep their relative order at the end.
    public static func sortedByKnob<T>(_ items: [T], by parameter: (T) -> ParameterID) -> [T] {
        let rank = Dictionary(allKnobs.enumerated().flatMap { offset, slot in
            LFOSelection.allCases.flatMap { lfo in
                [(slot.parameter(shift: false, lfo: lfo), offset * 2), (slot.parameter(shift: true, lfo: lfo), offset * 2 + 1)]
            }
        }, uniquingKeysWith: { first, _ in first })
        return items.enumerated()
            .sorted { (rank[parameter($0.element)] ?? .max, $0.offset) < (rank[parameter($1.element)] ?? .max, $1.offset) }
            .map(\.element)
    }
}
