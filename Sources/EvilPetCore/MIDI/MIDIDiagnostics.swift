import CoreMIDI
import Foundation

/// Independent CoreMIDI client for bring-up: its own ports, never routed through the
/// app's engine, throttle or echo suppressor, so its results isolate the transport.
public final class MIDIDiagnostics: @unchecked Sendable {
    /// Which CoreMIDI send API to use; comparing both isolates driver-conversion problems.
    public enum SendAPI: String, CaseIterable, Sendable {
        case eventList = "MIDISendEventList (UMP)"
        case packetList = "MIDISend (legacy)"
    }

    /// One endpoint row for the diagnostics table.
    public struct EndpointRow: Identifiable, Sendable, Hashable {
        public let direction: String
        public let info: MIDIEndpointInfo
        public var id: String { "\(direction)\(info.uniqueID)" }
    }

    private let lock = NSLock()
    private var client = MIDIClientRef()
    private var outputPort = MIDIPortRef()
    private var inputPort = MIDIPortRef()
    private var setupError: OSStatus = noErr

    public init() {
        setupError = MIDIClientCreateWithBlock("EVIL PET Diagnostics" as CFString, &client, nil)
        if setupError == noErr {
            setupError = MIDIOutputPortCreate(client, "Diagnostics Out" as CFString, &outputPort)
        }
    }

    deinit {
        MIDIClientDispose(client)
    }

    /// All online and offline endpoints with names and unique IDs.
    public func endpoints() -> [EndpointRow] {
        let destinations = (0..<MIDIGetNumberOfDestinations()).compactMap { CoreMIDITransport.info(for: MIDIGetDestination($0)) }
        let sources = (0..<MIDIGetNumberOfSources()).compactMap { CoreMIDITransport.info(for: MIDIGetSource($0)) }
        return destinations.map { EndpointRow(direction: "OUT", info: $0) } + sources.map { EndpointRow(direction: "IN", info: $0) }
    }

    /// Sends one message to a destination and returns CoreMIDI's status.
    /// - Parameters:
    ///   - message: Channel message to send.
    ///   - destinationID: Unique ID of the destination endpoint.
    ///   - api: CoreMIDI API to use.
    /// - Returns: `noErr` (0) when CoreMIDI accepted the data, otherwise the error. A
    ///   kMIDIObjectNotFound-style result is returned if the destination is gone.
    public func send(_ message: MIDIMessage, to destinationID: Int32, api: SendAPI) -> OSStatus {
        guard setupError == noErr else { return setupError }
        var object = MIDIObjectRef()
        var type = MIDIObjectType.other
        let found = MIDIObjectFindByUniqueID(destinationID, &object, &type)
        guard found == noErr, type == .destination else { return found == noErr ? kMIDIObjectNotFound : found }
        let destination = MIDIEndpointRef(object)
        let port = lock.withLock { outputPort }
        switch api {
        case .eventList:
            guard var word = UMPCodec.encode(message) else { return kMIDIMessageSendErr }
            var list = MIDIEventList()
            let packet = MIDIEventListInit(&list, ._1_0)
            _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
            return MIDISendEventList(port, destination, &list)
        case .packetList:
            let bytes = message.bytes
            var list = MIDIPacketList()
            let packet = MIDIPacketListInit(&list)
            _ = MIDIPacketListAdd(&list, MemoryLayout<MIDIPacketList>.size, packet, 0, bytes.count, bytes)
            return MIDISend(port, destination, &list)
        }
    }

    /// Listens on every source, reporting (source unique ID, messages). nil stops.
    public func listen(_ handler: (@Sendable (Int32, [MIDIMessage]) -> Void)?) {
        lock.lock()
        defer { lock.unlock() }
        if inputPort != 0 {
            MIDIPortDispose(inputPort)
            inputPort = 0
        }
        guard let handler, setupError == noErr else { return }
        let sources = (0..<MIDIGetNumberOfSources()).map(MIDIGetSource)
        let ids: [Int32] = sources.map { source in
            var value: Int32 = 0
            MIDIObjectGetIntegerProperty(source, kMIDIPropertyUniqueID, &value)
            return value
        }
        let status = MIDIInputPortCreateWithProtocol(client, "Diagnostics In" as CFString, ._1_0, &inputPort) { list, refCon in
            let index = Int(bitPattern: refCon) - 1
            guard ids.indices.contains(index) else { return }
            let messages = UMPCodec.decode(CoreMIDITransport.words(in: list)).filter { $0 != .clock && $0 != .activeSensing }
            if !messages.isEmpty { handler(ids[index], messages) }
        }
        guard status == noErr else { return }
        for (index, source) in sources.enumerated() {
            MIDIPortConnectSource(inputPort, source, UnsafeMutableRawPointer(bitPattern: index + 1))
        }
    }

    /// Human-readable OSStatus.
    public static func describe(_ status: OSStatus) -> String {
        switch status {
        case noErr: return "OK (0) — accepted by CoreMIDI"
        case kMIDIObjectNotFound: return "\(status) destination not found"
        case kMIDIInvalidPort: return "\(status) invalid port"
        case kMIDINoConnection: return "\(status) no connection"
        case kMIDIMessageSendErr: return "\(status) send error"
        default: return "\(status)"
        }
    }
}
