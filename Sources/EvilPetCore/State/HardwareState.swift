/// Who set a parameter's current value, as far as the app can know.
///
/// The EVIL PET sends no state dump, so the app never knows the full device state. Per the
/// manual, a received CC overrides the knob until the physical knob is moved again.
public enum ValueOrigin: String, Codable, Sendable {
    /// Not sent or received this session: the shown value is only the app's assumption.
    case unknown
    /// The app sent this value; the device follows it until its knob is moved.
    case app
    /// The device reported this value (knob moved with SEND CC on).
    case hardware
}

/// The app's model of the device's parameter values, with origin tracking.
public struct HardwareState: Sendable, Equatable {
    public private(set) var values: [ParameterID: UInt8]
    public private(set) var origins: [ParameterID: ValueOrigin]

    /// Starts from each parameter's neutral default, all origins unknown.
    public init() {
        values = Dictionary(uniqueKeysWithValues: ParameterRegistry.all.map { ($0.id, $0.defaultValue) })
        origins = [:]
    }

    public func value(_ id: ParameterID) -> UInt8 { values[id] ?? ParameterRegistry.definition(id).defaultValue }
    public func origin(_ id: ParameterID) -> ValueOrigin { origins[id] ?? .unknown }

    /// Records a value the app is about to transmit.
    public mutating func applyLocal(_ id: ParameterID, _ value: UInt8) {
        values[id] = min(value, 127)
        origins[id] = .app
    }

    /// Records a value reported by the hardware. Returns true when anything changed.
    @discardableResult
    public mutating func applyRemote(_ id: ParameterID, _ value: UInt8) -> Bool {
        let changed = values[id] != value || origins[id] != .hardware
        values[id] = min(value, 127)
        origins[id] = .hardware
        return changed
    }

    /// Replaces values without claiming they reached the device (e.g. restored on launch).
    public mutating func assume(_ snapshot: [ParameterID: UInt8]) {
        for (id, value) in snapshot {
            values[id] = min(value, 127)
            origins[id] = .unknown
        }
    }

    /// Marks every value as unknown, e.g. after the MIDI connection changed.
    public mutating func invalidateOrigins() { origins.removeAll() }
}
