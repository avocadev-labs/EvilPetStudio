import Foundation

/// Port selection, transport switching and automatic reconnection.
extension StudioController {
    /// Transport currently in use.
    var activeTransport: MIDITransport? {
        settings.useVirtualDevice ? virtualDevice : coreMIDI
    }

    public var isConnected: Bool {
        guard let transport = activeTransport else { return false }
        return transport.connectedInput != nil || transport.connectedOutput != nil
    }

    public var connectedInputID: Int32? { activeTransport?.connectedInput }

    /// The adapter's input and output ports are connected and online (virtual device: always).
    var adapterIsOnline: Bool {
        if settings.useVirtualDevice { return connectedInputID != nil }
        guard let input = connectedInputID, let output = connectedOutputID else { return false }
        return sources.contains { $0.uniqueID == input && $0.isOnline }
            && destinations.contains { $0.uniqueID == output && $0.isOnline }
    }
    public var connectedOutputID: Int32? { activeTransport?.connectedOutput }

    /// An output is selected and online (virtual device: selected), so a send can leave the Mac.
    /// Says nothing about whether the PET received or acted on it.
    public var canReachOutput: Bool {
        guard let output = connectedOutputID else { return false }
        return settings.useVirtualDevice || destinations.contains { $0.uniqueID == output && $0.isOnline }
    }

    public var connectedInputName: String?{ name(of: activeTransport?.connectedInput, in: sources) }
    public var connectedOutputName: String? { name(of: activeTransport?.connectedOutput, in: destinations) }

    /// Activates CoreMIDI or the virtual device according to settings.
    func startTransport() {
        transportError = nil
        if settings.useVirtualDevice {
            engine.setTransport(virtualDevice)
            try? virtualDevice.connectInput(VirtualEvilPet.sourceID)
            try? virtualDevice.selectOutput(VirtualEvilPet.destinationID)
        } else {
            do {
                if coreMIDI == nil {
                    let transport = try CoreMIDITransport()
                    transport.setSetupChangedHandler { [weak self] in
                        DispatchQueue.main.async { MainActor.assumeIsolated { self?.refreshEndpoints() } }
                    }
                    coreMIDI = transport
                }
                if let coreMIDI { engine.setTransport(coreMIDI) }
            } catch {
                transportError = "CoreMIDI unavailable: \(error)"
            }
        }
        invalidateDeviceState()
        refreshEndpoints()
        log(.ignored, "Transport: \(settings.useVirtualDevice ? virtualDevice.name : "CoreMIDI")")
    }

    /// Re-reads ports and reconnects saved ones that reappeared.
    public func refreshEndpoints() {
        guard let transport = activeTransport else {
            sources = []
            destinations = []
            return
        }
        sources = transport.sources()
        destinations = transport.destinations()
        defer { refreshPresence() }
        guard !settings.useVirtualDevice else { return }
        autoSelectIfUnconfigured()
        guard settings.autoReconnect else { return }
        if transport.connectedInput == nil || !sources.contains(where: { $0.uniqueID == transport.connectedInput }),
           let match = resolve(id: settings.inputID, name: settings.inputName, in: sources) {
            connect(input: match, persist: false)
        }
        if transport.connectedOutput == nil || !destinations.contains(where: { $0.uniqueID == transport.connectedOutput }),
           let match = resolve(id: settings.outputID, name: settings.outputName, in: destinations) {
            connect(output: match, persist: false)
        }
    }

    /// Selects an input port (nil disconnects) and remembers it.
    public func selectInput(_ endpoint: MIDIEndpointInfo?) {
        guard let endpoint else {
            try? activeTransport?.connectInput(nil)
            if !settings.useVirtualDevice { (settings.inputID, settings.inputName) = (nil, nil) }
            objectWillChange.send()
            return
        }
        connect(input: endpoint, persist: true)
    }

    /// Selects an output port (nil stops sending) and remembers it.
    public func selectOutput(_ endpoint: MIDIEndpointInfo?) {
        guard let endpoint else {
            try? activeTransport?.selectOutput(nil)
            if !settings.useVirtualDevice { (settings.outputID, settings.outputName) = (nil, nil) }
            objectWillChange.send()
            return
        }
        connect(output: endpoint, persist: true)
    }

    private func connect(input endpoint: MIDIEndpointInfo, persist: Bool) {
        do {
            try activeTransport?.connectInput(endpoint.uniqueID)
            if persist, !settings.useVirtualDevice { (settings.inputID, settings.inputName) = (endpoint.uniqueID, endpoint.name) }
            log(.ignored, "Input connected: \(endpoint.name)")
            transportError = nil
        } catch {
            transportError = "Could not open \(endpoint.name): \(error)"
        }
        objectWillChange.send()
    }

    private func connect(output endpoint: MIDIEndpointInfo, persist: Bool) {
        releaseAllNotes()  // on the old output, so no note hangs there
        do {
            try activeTransport?.selectOutput(endpoint.uniqueID)
            if persist, !settings.useVirtualDevice { (settings.outputID, settings.outputName) = (endpoint.uniqueID, endpoint.name) }
            log(.ignored, "Output selected: \(endpoint.name)")
            invalidateDeviceState()
            transportError = nil
        } catch {
            transportError = "Could not open \(endpoint.name): \(error)"
        }
        objectWillChange.send()
    }

    /// On first launch, take the single online USB MIDI adapter if there is exactly one.
    /// With several adapters the choice is left to the user or to `identifyEvilPet()`.
    private func autoSelectIfUnconfigured() {
        guard settings.outputID == nil, settings.outputName == nil,
              let pair = EndpointMatcher.soleAdapter(sources: sources, destinations: destinations) else { return }
        (settings.outputID, settings.outputName) = (pair.destination.uniqueID, pair.destination.name)
        if settings.inputID == nil, let source = pair.source {
            (settings.inputID, settings.inputName) = (source.uniqueID, source.name)
        }
    }

    // MARK: - Identify

    /// Listens on all sources until an EVIL PET CC arrives (user turns a knob), then selects
    /// that source, the destination on the same cable, and the channel the CC came on.
    /// - Parameter timeout: Seconds before giving up.
    public func identifyEvilPet(timeout: TimeInterval = 60) {
        guard let coreMIDI, !settings.useVirtualDevice else { return }
        identifyStatus = .listening
        coreMIDI.listenToAllSources { [weak self] sourceID, messages in
            guard let hit = messages.lazy.compactMap(Self.evilPetCC).first else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finishIdentify(sourceID: sourceID, channel: hit) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.identifyStatus == .listening else { return }
                self.coreMIDI?.listenToAllSources(nil)
                self.identifyStatus = .timedOut
            }
        }
    }

    public func cancelIdentify() {
        coreMIDI?.listenToAllSources(nil)
        identifyStatus = .idle
    }

    /// Channel of a message if it is a CC the EVIL PET sends from its knobs.
    nonisolated static func evilPetCC(_ message: MIDIMessage) -> UInt8? {
        guard case .controlChange(let channel, let cc, _) = message,
              let definition = ParameterRegistry.definition(forCC: cc), definition.panelLabel != nil else { return nil }
        return channel
    }

    private func finishIdentify(sourceID: Int32, channel: UInt8) {
        guard identifyStatus == .listening else { return }
        coreMIDI?.listenToAllSources(nil)
        refreshEndpoints()
        guard let source = sources.first(where: { $0.uniqueID == sourceID }) else { return }
        selectInput(source)
        if let destination = EndpointMatcher.destination(pairedWith: source, in: destinations) {
            selectOutput(destination)
        }
        settings.channel = Int(channel) + 1
        identifyStatus = .found(port: source.name, channel: Int(channel) + 1)
    }

    // MARK: - Bring-up test

    /// Sends CC49 (POSITION) = 0, 64, 127 one second apart; the [...] window on the OLED
    /// should jump left, centre, right.
    public func runPositionTest() {
        for (step, value) in [UInt8(0), 64, 127].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step)) { [weak self] in
                MainActor.assumeIsolated { self?.setValue(.position, value) }
            }
        }
    }

    /// Matches a saved port by unique ID first, then by name (IDs can change after driver reinstall).
    private func resolve(id: Int32?, name: String?, in endpoints: [MIDIEndpointInfo]) -> MIDIEndpointInfo? {
        if let id, let byID = endpoints.first(where: { $0.uniqueID == id }) { return byID }
        guard let name else { return nil }
        return endpoints.first { $0.name == name }
    }

    private func name(of id: Int32?, in endpoints: [MIDIEndpointInfo]) -> String? {
        guard let id else { return nil }
        return endpoints.first { $0.uniqueID == id }?.name ?? "Port \(id) (offline)"
    }
}
