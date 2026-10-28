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

/// One key's state as the UI should show it.
public struct KeyStateReading: Equatable, Sendable {
    /// Best-known state: the newer of requested and reported; nil when unknown.
    public let isOn: Bool?
    public let confidence: StateConfidence
    /// What the editor last asked for, if anything.
    public let requested: Bool?
    /// What the device last reported, if anything.
    public let reported: Bool?

    public static let unknown = KeyStateReading(isOn: nil, confidence: .unknown, requested: nil, reported: nil)

    /// The level a click should send: the opposite of the best-known state (unknown → on).
    /// Always an absolute value, so a stale state never blindly inverts the device.
    public var toggledTarget: Bool { !(isOn ?? false) }
}

/// Tracks requested (sent by the editor) and reported (transmitted by the device) states of the
/// level-CC panel keys separately. Whichever happened last wins; a report always counts as
/// confirmed, a request only as inferred. Pure value type so the rules are unit-testable.
public struct KeyStateTracker: Equatable, Sendable {
    private struct Event: Equatable, Sendable {
        let isOn: Bool
        let sequence: Int
    }

    private var requested: [ParameterID: Event] = [:]
    private var reported: [ParameterID: Event] = [:]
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

    /// Forgets everything, e.g. after the port or channel changed.
    public mutating func reset() {
        requested.removeAll()
        reported.removeAll()
    }

    /// The reading for one key.
    public func reading(_ id: ParameterID) -> KeyStateReading {
        let sent = requested[id]
        let heard = reported[id]
        switch (sent, heard) {
        case (nil, nil):
            return .unknown
        case let (sent?, heard?) where sent.sequence > heard.sequence:
            return KeyStateReading(isOn: sent.isOn, confidence: .inferred, requested: sent.isOn, reported: heard.isOn)
        case let (_, heard?):
            return KeyStateReading(isOn: heard.isOn, confidence: .confirmed, requested: sent?.isOn, reported: heard.isOn)
        case let (sent?, nil):
            return KeyStateReading(isOn: sent.isOn, confidence: .inferred, requested: sent.isOn, reported: nil)
        }
    }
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

    /// The level-CC key that drives `id`, if any.
    public static func key(for id: ParameterID) -> PanelKey? {
        allCases.first { $0.parameter == id }
    }
}
