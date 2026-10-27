import CoreMIDI
import Foundation

/// CoreMIDI-backed transport using the MIDI 1.0 UMP event-list API.
public final class CoreMIDITransport: MIDITransport, @unchecked Sendable {
    public let name = "CoreMIDI"
    private let lock = NSLock()
    private var client = MIDIClientRef()
    private var inputPort = MIDIPortRef()
    private var outputPort = MIDIPortRef()
    private var identifyPort = MIDIPortRef()
    private var inputEndpoint: MIDIEndpointRef = 0
    private var outputEndpoint: MIDIEndpointRef = 0
    private var inputID: Int32?
    private var outputID: Int32?
    private var receiveHandler: (@Sendable ([MIDIMessage]) -> Void)?
    private var setupHandler: (@Sendable () -> Void)?

    /// Creates the CoreMIDI client and ports.
    /// - Parameter clientName: Name shown in Audio MIDI Setup.
    public init(clientName: String = "EVIL PET Studio") throws {
        try check(MIDIClientCreateWithBlock(clientName as CFString, &client) { [weak self] notification in
            guard notification.pointee.messageID == .msgSetupChanged else { return }
            self?.lock.withLock { self?.setupHandler }?()
        }, "MIDIClientCreate")
        try check(MIDIInputPortCreateWithProtocol(client, "In" as CFString, ._1_0, &inputPort) { [weak self] list, _ in
            self?.handle(list)
        }, "MIDIInputPortCreate")
        try check(MIDIOutputPortCreate(client, "Out" as CFString, &outputPort), "MIDIOutputPortCreate")
    }

    deinit {
        MIDIPortDispose(inputPort)
        MIDIPortDispose(outputPort)
        MIDIClientDispose(client)
    }

    public func setReceiveHandler(_ handler: @escaping @Sendable ([MIDIMessage]) -> Void) {
        lock.withLock { receiveHandler = handler }
    }

    public func setSetupChangedHandler(_ handler: @escaping @Sendable () -> Void) {
        lock.withLock { setupHandler = handler }
    }

    public func sources() -> [MIDIEndpointInfo] {
        (0..<MIDIGetNumberOfSources()).compactMap { Self.info(for: MIDIGetSource($0)) }
    }

    public func destinations() -> [MIDIEndpointInfo] {
        (0..<MIDIGetNumberOfDestinations()).compactMap { Self.info(for: MIDIGetDestination($0)) }
    }

    public var connectedInput: Int32? { lock.withLock { inputID } }
    public var connectedOutput: Int32? { lock.withLock { outputID } }

    public func connectInput(_ uniqueID: Int32?) throws {
        lock.lock()
        defer { lock.unlock() }
        if inputEndpoint != 0 {
            MIDIPortDisconnectSource(inputPort, inputEndpoint)
            inputEndpoint = 0
            inputID = nil
        }
        guard let uniqueID else { return }
        let endpoint = try Self.endpoint(uniqueID: uniqueID)
        try check(MIDIPortConnectSource(inputPort, endpoint, nil), "MIDIPortConnectSource")
        inputEndpoint = endpoint
        inputID = uniqueID
    }

    public func selectOutput(_ uniqueID: Int32?) throws {
        lock.lock()
        defer { lock.unlock() }
        outputEndpoint = 0
        outputID = nil
        guard let uniqueID else { return }
        outputEndpoint = try Self.endpoint(uniqueID: uniqueID)
        outputID = uniqueID
    }

    @discardableResult
    public func send(_ messages: [MIDIMessage]) -> Bool {
        let words = messages.compactMap(UMPCodec.encode)
        guard !words.isEmpty else { return false }
        let (port, destination) = lock.withLock { (outputPort, outputEndpoint) }
        guard destination != 0 else { return false }
        // One word per packet; 64 words per list keeps the buffer small and fixed.
        let capacity = 1024
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: MemoryLayout<MIDIEventList>.alignment)
        defer { buffer.deallocate() }
        let list = buffer.bindMemory(to: MIDIEventList.self, capacity: 1)
        var ok = true
        for chunk in stride(from: 0, to: words.count, by: 64) {
            var packet = MIDIEventListInit(list, ._1_0)
            for word in words[chunk..<min(chunk + 64, words.count)] {
                var value = word
                packet = MIDIEventListAdd(list, capacity, packet, 0, 1, &value)
            }
            ok = MIDISendEventList(port, destination, list) == noErr && ok
        }
        return ok
    }

    // MARK: - Private

    private func handle(_ list: UnsafePointer<MIDIEventList>) {
        let messages = UMPCodec.decode(Self.words(in: list))
        guard !messages.isEmpty, let handler = lock.withLock({ receiveHandler }) else { return }
        handler(messages)
    }

    private static func endpoint(uniqueID: Int32) throws -> MIDIEndpointRef {
        var object = MIDIObjectRef()
        var type = MIDIObjectType.other
        let status = MIDIObjectFindByUniqueID(uniqueID, &object, &type)
        guard status == noErr, object != 0 else { throw MIDITransportError.endpointNotFound(uniqueID) }
        return MIDIEndpointRef(object)
    }

    private static func info(for endpoint: MIDIEndpointRef) -> MIDIEndpointInfo? {
        guard endpoint != 0 else { return nil }
        var uniqueID: Int32 = 0
        guard MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uniqueID) == noErr else { return nil }
        var offline: Int32 = 0
        MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyOffline, &offline)
        let display = string(endpoint, kMIDIPropertyDisplayName) ?? "Unnamed port \(uniqueID)"
        var entity = MIDIEntityRef()
        var device = MIDIDeviceRef()
        if MIDIEndpointGetEntity(endpoint, &entity) == noErr, entity != 0 {
            MIDIEntityGetDevice(entity, &device)
        }
        return MIDIEndpointInfo(
            uniqueID: uniqueID, name: display,
            deviceName: device == 0 ? nil : string(device, kMIDIPropertyName),
            manufacturer: device == 0 ? nil : string(device, kMIDIPropertyManufacturer),
            isOnline: offline == 0)
    }

    private static func string(_ object: MIDIObjectRef, _ property: CFString) -> String? {
        var value: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(object, property, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    // MARK: - Identify listener

    public func listenToAllSources(_ handler: (@Sendable (Int32, [MIDIMessage]) -> Void)?) {
        lock.lock()
        defer { lock.unlock() }
        if identifyPort != 0 {
            MIDIPortDispose(identifyPort)
            identifyPort = 0
        }
        guard let handler else { return }
        let sources = (0..<MIDIGetNumberOfSources()).map(MIDIGetSource)
        let ids = sources.map { Self.info(for: $0)?.uniqueID ?? 0 }
        let status = MIDIInputPortCreateWithProtocol(client, "Identify" as CFString, ._1_0, &identifyPort) { list, refCon in
            let index = Int(bitPattern: refCon) - 1
            guard ids.indices.contains(index) else { return }
            let messages = UMPCodec.decode(Self.words(in: list))
            if !messages.isEmpty { handler(ids[index], messages) }
        }
        guard status == noErr else { return }
        for (index, source) in sources.enumerated() {
            MIDIPortConnectSource(identifyPort, source, UnsafeMutableRawPointer(bitPattern: index + 1))
        }
    }

    static func words(in list: UnsafePointer<MIDIEventList>) -> [UInt32] {
        var words: [UInt32] = []
        let offset = MemoryLayout<MIDIEventPacket>.offset(of: \.words) ?? 12
        for packet in list.unsafeSequence() {
            let base = UnsafeRawPointer(packet).advanced(by: offset).assumingMemoryBound(to: UInt32.self)
            words.append(contentsOf: UnsafeBufferPointer(start: base, count: Int(packet.pointee.wordCount)))
        }
        return words
    }
}

private func check(_ status: OSStatus, _ operation: String) throws {
    guard status == noErr else { throw MIDITransportError.coreMIDI(status: status, operation: operation) }
}
