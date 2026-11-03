/// How sure the app is about a panel key's state on the device.
public enum StateConfidence: String, Sendable {
    /// The device itself transmitted the value (hardware press or preset load).
    case confirmed
    /// The app sent the value. The device sends no acknowledgement (verified on hardware:
    /// a sent CC59 returns only its THRU echo), so this is the requested state, not proof.
    case inferred
    /// Nothing sent or reported since launch / the last connection change.
    case unknown
}

/// What a level-CC key's LED shows. Only a device report can make it green or grey.
public enum KeyIndicator: Equatable, Sendable {
    /// The device reported ON.
    case confirmedOn
    /// The device reported OFF.
    case confirmedOff
    /// The app sent (or the user aligned) this state; the device has not confirmed it.
    case unconfirmed(Bool)
    /// Nothing sent, reported or aligned since launch / the last connection change / Resync.
    case unknown
}

/// Where the best-known state came from.
public enum StateBasis: String, Sendable {
    /// The device transmitted it (hardware press or preset load).
    case device
    /// The app sent it; the EVIL PET never acknowledges a received CC.
    case sent
    /// The user told the app what the hardware shows (no MIDI involved).
    case aligned
    case none
}

/// One key's state: requested, confirmed hardware and displayed state kept apart.
public struct KeyStateReading: Equatable, Sendable {
    /// Best-known state: the newest of requested, reported and aligned; nil when unknown.
    public let isOn: Bool?
    public let confidence: StateConfidence
    public let basis: StateBasis
    /// What the editor last asked the hardware to do, if anything.
    public let requested: Bool?
    /// What the device last reported, if anything.
    public let reported: Bool?

    public static let unknown = KeyStateReading(isOn: nil, confidence: .unknown, basis: .none, requested: nil, reported: nil)

    /// The local UI state.
    public var indicator: KeyIndicator {
        switch (confidence, isOn) {
        case (.confirmed, true?): return .confirmedOn
        case (.confirmed, false?): return .confirmedOff
        case (_, let state?): return .unconfirmed(state)
        default: return .unknown
        }
    }

    /// The level a click should send: the opposite of the best-known state (unknown → on).
    /// Always an absolute value, never a relative "toggle" command, so a wrong guess can be
    /// corrected by one more click and never flips the device blindly.
    public var toggledTarget: Bool { !(isOn ?? false) }
}

/// Tracks, per level-CC panel key, what the editor requested, what the device reported and what
/// the user aligned by hand. Whichever happened last is the best-known state; only a device report
/// counts as confirmed. Pure value type so the rules are unit-testable.
public struct KeyStateTracker: Equatable, Sendable {
    private struct Event: Equatable, Sendable {
        let isOn: Bool
        let sequence: Int
    }

    private var requested: [ParameterID: Event] = [:]
    private var reported: [ParameterID: Event] = [:]
    private var aligned: [ParameterID: Event] = [:]
    private var sequence = 0

    public init() {}

    /// The editor sent `isOn` for `id`.
    public mutating func request(_ id: ParameterID, _ isOn: Bool) {
        sequence += 1
        requested[id] = Event(isOn: isOn, sequence: sequence)
    }

    /// The device transmitted `isOn` for `id` (never call this for a THRU echo).
    public mutating func report(_ id: ParameterID, _ isOn: Bool) {
        sequence += 1
        reported[id] = Event(isOn: isOn, sequence: sequence)
    }

    /// The user says the hardware shows `isOn`; nothing is sent and nothing is confirmed.
    public mutating func align(_ id: ParameterID, _ isOn: Bool) {
        sequence += 1
        aligned[id] = Event(isOn: isOn, sequence: sequence)
    }

    /// Forgets everything (connection change, Resync). Sends nothing.
    public mutating func reset() {
        requested.removeAll()
        reported.removeAll()
        aligned.removeAll()
    }

    /// The reading for one key.
    public func reading(_ id: ParameterID) -> KeyStateReading {
        let candidates: [(Event, StateBasis)] = [(requested[id], .sent), (reported[id], .device), (aligned[id], .aligned)]
            .compactMap { event, basis in event.map { ($0, basis) } }
        guard let (latest, basis) = candidates.max(by: { $0.0.sequence < $1.0.sequence }) else { return .unknown }
        return KeyStateReading(isOn: latest.isOn, confidence: basis == .device ? .confirmed : .inferred, basis: basis,
                               requested: requested[id]?.isOn, reported: reported[id]?.isOn)
    }
}

/// How the EVIL PET's own CC58 / CC59 / CC69 values map to ON. One place, so a polarity found on
/// the hardware is fixed once for the keycaps, settings switches and menu bar alike.
public enum KeyFeedbackPolarity {
    /// - Parameters: value: the CC value the device transmitted; key: the panel key it belongs to.
    /// - Returns: whether that value means the key is ON on the hardware.
    public static func isOn(reported value: UInt8, for key: PanelKey) -> Bool { ValueCodec.isOn(value) }
}

/// The physical behaviour of each panel key, for the capability audit and the UI.
public enum PanelKey: String, CaseIterable, Sendable {
    case play, record, bypass, shift, clearInit, random, lfoAssign, lfoSelect

    public enum Behavior: String, Sendable {
        /// Level CC (> 63 = on): the device holds the state; the app can set it absolutely.
        case levelCC
        /// Editor-only latch with no MIDI command (the hardware LED is not driven).
        case editorLatch
        /// One-shot action with no persistent state.
        case command
        /// Opens an editor panel; no device state.
        case editorPanel
        /// Cycles an editor-side selection.
        case selector
    }

    public var behavior: Behavior {
        switch self {
        case .play, .record, .bypass: return .levelCC
        case .shift: return .editorLatch
        case .clearInit, .random: return .command
        case .lfoAssign: return .editorPanel
        case .lfoSelect: return .selector
        }
    }

    /// The parameter a level-CC key drives; nil for editor-only keys.
    public var parameter: ParameterID? {
        switch self {
        case .play: return .playEnable
        case .record: return .recordEnable
        case .bypass: return .bypassEnable
        default: return nil
        }
    }

    /// Whether the device transmits this key's state itself, i.e. whether it can ever be CONFIRMED.
    /// PLAY / BYPASS: CC58 / CC59 seen on physical presses (2026-10-28 capture); RECORD: CC69 on
    /// preset load. No key acknowledges a state the app sends, and no key can be queried.
    public var deviceTransmitsState: Bool { behavior == .levelCC }

    /// The level-CC key that drives `id`, if any.
    public static func key(for id: ParameterID) -> PanelKey? {
        allCases.first { $0.parameter == id }
    }
}
