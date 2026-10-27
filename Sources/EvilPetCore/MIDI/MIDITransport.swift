/// A MIDI source or destination as presented to the user.
public struct MIDIEndpointInfo: Identifiable, Hashable, Codable, Sendable {
    /// CoreMIDI unique ID, stable across launches and reconnects of the same port.
    public let uniqueID: Int32
    public let name: String
    /// Parent CoreMIDI device name; nil for virtual endpoints published by other apps.
    public let deviceName: String?
    public let manufacturer: String?
    public let isOnline: Bool

    public var id: Int32 { uniqueID }

    public init(uniqueID: Int32, name: String, deviceName: String? = nil, manufacturer: String? = nil, isOnline: Bool = true) {
        self.uniqueID = uniqueID
        self.name = name
        self.deviceName = deviceName
        self.manufacturer = manufacturer
        self.isOnline = isOnline
    }

    /// Heuristic for a plain USB-to-DIN MIDI cable/interface, which is how an EVIL PET (DIN
    /// MIDI only) reaches the Mac. Such cables never carry the instrument's name.
    public var isLikelyMIDIAdapter: Bool {
        let text = [name, deviceName ?? "", manufacturer ?? ""].joined(separator: " ").lowercased()
        let markers = ["usb midi", "generic", "doremidi", "um-one", "midisport", "midi cable",
                       "midi interface", "umh-", "ucx ii", "fireface", "midihub", "midi 1x1"]
        return markers.contains { text.contains($0) }
    }

    /// Ports that cannot be an EVIL PET connection (software buses, network sessions).
    public var isSoftwarePort: Bool {
        let text = [name, deviceName ?? ""].joined(separator: " ").lowercased()
        return deviceName == nil || text.contains("iac driver") || text.contains("network") || text.contains("bluetooth")
    }

    /// True when a destination belongs to the same physical device as this source.
    public func isSameDevice(as other: MIDIEndpointInfo) -> Bool {
        guard let deviceName, let otherDevice = other.deviceName else { return false }
        return deviceName == otherDevice
    }
}

/// Picks the port pair to use when nothing has been configured yet.
public enum EndpointMatcher {
    /// Returns the only online MIDI adapter's (source, destination), or nil when the choice is
    /// ambiguous (then the user picks, or the identify listener decides).
    public static func soleAdapter(sources: [MIDIEndpointInfo], destinations: [MIDIEndpointInfo])
        -> (source: MIDIEndpointInfo?, destination: MIDIEndpointInfo)? {
        let candidates = destinations.filter { $0.isOnline && !$0.isSoftwarePort && $0.isLikelyMIDIAdapter }
        guard candidates.count == 1, let destination = candidates.first else { return nil }
        return (sources.first { $0.isOnline && $0.isSameDevice(as: destination) }, destination)
    }

    /// The destination that pairs with a source on the same device.
    public static func destination(pairedWith source: MIDIEndpointInfo, in destinations: [MIDIEndpointInfo]) -> MIDIEndpointInfo? {
        destinations.first { $0.isSameDevice(as: source) && $0.isOnline }
    }
}

public enum MIDITransportError: Error, Equatable {
    case endpointNotFound(Int32)
    case coreMIDI(status: Int32, operation: String)
}

/// Abstract MIDI I/O so the app runs against CoreMIDI or the in-process virtual device.
///
/// Callbacks may arrive on any thread; implementations must be thread-safe.
public protocol MIDITransport: AnyObject, Sendable {
    /// Human-readable transport name for diagnostics.
    var name: String { get }
    /// Called with every decoded incoming message batch.
    func setReceiveHandler(_ handler: @escaping @Sendable ([MIDIMessage]) -> Void)
    /// Called when ports appear, disappear or change.
    func setSetupChangedHandler(_ handler: @escaping @Sendable () -> Void)
    func sources() -> [MIDIEndpointInfo]
    func destinations() -> [MIDIEndpointInfo]
    /// Connects one input source, replacing the current one. nil disconnects.
    func connectInput(_ uniqueID: Int32?) throws
    /// Selects the output destination. nil disables sending.
    func selectOutput(_ uniqueID: Int32?) throws
    var connectedInput: Int32? { get }
    var connectedOutput: Int32? { get }
    /// Sends messages immediately. Returns false when no output is selected or sending failed.
    @discardableResult func send(_ messages: [MIDIMessage]) -> Bool
    /// Listens on every online source at once, tagging messages with their source unique ID,
    /// to find which port the EVIL PET is on. nil stops listening.
    func listenToAllSources(_ handler: (@Sendable (Int32, [MIDIMessage]) -> Void)?)
}
