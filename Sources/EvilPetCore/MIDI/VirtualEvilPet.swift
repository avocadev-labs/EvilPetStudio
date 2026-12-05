import Foundation

/// In-process stand-in for an EVIL PET, used for testing without hardware.
///
/// Models only documented behaviour: it accepts the chart's CCs on its channel, mirrors
/// everything it receives to its output when MIDI THRU is on (the device default), and
/// sends a CC when one of its "knobs" is moved (SEND CC on). It produces no audio.
public final class VirtualEvilPet: MIDITransport, @unchecked Sendable {
    public static let sourceID: Int32 = -0x0E71
    public static let destinationID: Int32 = -0x0E72

    public let name = "Virtual EVIL PET"
    private let lock = NSLock()
    private var receiveHandler: (@Sendable ([MIDIMessage]) -> Void)?
    private var inputID: Int32?
    private var outputID: Int32?
    private var values: [UInt8: UInt8] = [:]
    private var received: [MIDIMessage] = []

    /// Every message the virtual device's MIDI IN received, in order.
    public var receivedMessages: [MIDIMessage] { lock.withLock { received } }

    /// Device MIDI channel, 0-based; nil = ANY.
    public var deviceChannel: UInt8? {
        get { lock.withLock { channel } }
        set { lock.withLock { channel = newValue } }
    }
    /// MIDI THRU setting (ON by default on the hardware).
    public var thruEnabled: Bool {
        get { lock.withLock { thru } }
        set { lock.withLock { thru = newValue } }
    }
    private var channel: UInt8? = 0
    private var thru = true

    public init() {}

    public func setReceiveHandler(_ handler: @escaping @Sendable ([MIDIMessage]) -> Void) {
        lock.withLock { receiveHandler = handler }
    }

    public func setSetupChangedHandler(_ handler: @escaping @Sendable () -> Void) {}

    public func sources() -> [MIDIEndpointInfo] {
        [MIDIEndpointInfo(uniqueID: Self.sourceID, name: "EVIL PET (virtual) OUT", deviceName: "Virtual EVIL PET")]
    }

    public func destinations() -> [MIDIEndpointInfo] {
        [MIDIEndpointInfo(uniqueID: Self.destinationID, name: "EVIL PET (virtual) IN", deviceName: "Virtual EVIL PET")]
    }

    public var connectedInput: Int32? { lock.withLock { inputID } }
    public var connectedOutput: Int32? { lock.withLock { outputID } }

    public func connectInput(_ uniqueID: Int32?) throws {
        guard uniqueID == nil || uniqueID == Self.sourceID else { throw MIDITransportError.endpointNotFound(uniqueID ?? 0) }
        lock.withLock { inputID = uniqueID }
    }

    public func selectOutput(_ uniqueID: Int32?) throws {
        guard uniqueID == nil || uniqueID == Self.destinationID else { throw MIDITransportError.endpointNotFound(uniqueID ?? 0) }
        lock.withLock { outputID = uniqueID }
    }

    /// Receives messages from the app as the device's MIDI IN would.
    @discardableResult
    public func send(_ messages: [MIDIMessage]) -> Bool {
        let (echo, handler): ([MIDIMessage], (@Sendable ([MIDIMessage]) -> Void)?) = lock.withLock {
            guard outputID != nil else { return ([], nil) }
            received += messages
            for case .controlChange(let ch, let cc, let value) in messages where accepts(ch) && ParameterRegistry.definition(forCC: cc) != nil {
                values[cc] = value
            }
            return (thru ? messages : [], inputID == nil ? nil : receiveHandler)
        }
        if !echo.isEmpty { handler?(echo) }
        return lock.withLock { outputID != nil }
    }

    /// The virtual device has a single source, so identification is trivial.
    public func listenToAllSources(_ handler: (@Sendable (Int32, [MIDIMessage]) -> Void)?) {}

    /// Simulates turning a physical knob: the device sends the parameter's CC.
    public func turnKnob(_ id: ParameterID, to value: UInt8) {
        let cc = ParameterRegistry.definition(id).cc
        let (message, handler): (MIDIMessage, (@Sendable ([MIDIMessage]) -> Void)?) = lock.withLock {
            values[cc] = value
            return (.controlChange(channel: channel ?? 0, controller: cc, value: value), inputID == nil ? nil : receiveHandler)
        }
        handler?([message])
    }

    /// Last value the virtual device accepted for a CC (for tests and diagnostics).
    public func value(forCC cc: UInt8) -> UInt8? { lock.withLock { values[cc] } }

    private func accepts(_ messageChannel: UInt8) -> Bool { channel == nil || channel == messageChannel }
}
