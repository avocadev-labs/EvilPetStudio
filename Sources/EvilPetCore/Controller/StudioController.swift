import Combine
import Foundation

/// Main-thread model the UI binds to. Owns the hardware-state model, routes local edits to
/// the MIDI engine and applies classified incoming MIDI.
@MainActor
public final class StudioController: ObservableObject {
    @Published public internal(set) var state = HardwareState()
    @Published public var settings: MIDISettings {
        didSet { settingsDidChange(from: oldValue) }
    }
    @Published public var shiftActive = false
    @Published public var lfoSelection: LFOSelection = .lfo1
    /// Parameter most recently changed from either side, for the OLED readout.
    @Published public internal(set) var lastTouched: (id: ParameterID, origin: ValueOrigin)?
    @Published public internal(set) var lastTransmit: Date?
    @Published public internal(set) var lastReceive: Date?
    @Published public internal(set) var monitor = MonitorLog()
    @Published public var monitorPaused = false
    @Published public internal(set) var statistics = MIDIStatistics()
    /// Channels (0-based) on which EVIL PET CCs were heard, with counts. Used by the probe.
    @Published public internal(set) var heardChannels: [UInt8: Int] = [:]
    @Published public internal(set) var sources: [MIDIEndpointInfo] = []
    @Published public internal(set) var destinations: [MIDIEndpointInfo] = []
    @Published public internal(set) var transportError: String?
    @Published public internal(set) var playHeld = false
    @Published public var playLatch = false
    @Published public internal(set) var bypassActive = false
    /// Program number the encoder points at (0…127). Sent only on encoder click.
    @Published public internal(set) var programIndex = 0
    @Published public internal(set) var lastSentProgram: Int?
    @Published public internal(set) var identifyStatus: IdentifyStatus = .idle
    /// Pinned controls shown on the Favorites page, in user order.
    @Published public private(set) var favorites: [ParameterID] = []

    /// Progress of the "turn a knob to find the EVIL PET" listener.
    public enum IdentifyStatus: Equatable, Sendable {
        case idle, listening, timedOut
        case found(port: String, channel: Int)
    }

    let engine: MIDIEngine
    let store: PreferenceStore
    let virtualDevice = VirtualEvilPet()
    var coreMIDI: CoreMIDITransport?
    private var statsTimer: Timer?
    private var saveWork: DispatchWorkItem?

    /// - Parameter store: Preference storage (inject a suite for tests).
    public init(store: PreferenceStore = PreferenceStore()) {
        self.store = store
        let loaded = (store.load(MIDISettings.self, key: PreferenceStore.settingsKey) ?? MIDISettings()).validated()
        self.settings = loaded
        self.engine = MIDIEngine(transport: virtualDevice,
                                 throttleInterval: loaded.throttleMilliseconds / 1000,
                                 echoWindow: loaded.echoWindowMilliseconds / 1000)
        if let saved = store.load([ParameterID: UInt8].self, key: PreferenceStore.lastStateKey) {
            state.assume(saved)
        }
        favorites = store.load([ParameterID].self, key: PreferenceStore.favoritesKey) ?? Self.defaultFavorites
        engine.setHandlers(
            inbound: { [weak self] batch in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.handleInbound(batch) } }
            },
            outbound: { [weak self] messages in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.handleOutbound(messages) } }
            })
        startTransport()
        statsTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshStatistics() }
        }
    }

    /// The virtual device, exposed so diagnostics can simulate hardware knob moves.
    public var virtualEvilPet: VirtualEvilPet { virtualDevice }

    // MARK: - Parameters

    public func value(_ id: ParameterID) -> UInt8 { state.value(id) }
    public func origin(_ id: ParameterID) -> ValueOrigin { state.origin(id) }

    /// Whether the app may transmit this parameter. CC58/59/97 are not in the manual and change
    /// play/bypass/radio state, so they stay opt-in until confirmed on hardware.
    public func isSendable(_ id: ParameterID) -> Bool {
        ParameterRegistry.definition(id).group != .undocumented || settings.enableReservedCCs
    }

    // MARK: - Favorites

    public static let defaultFavorites: [ParameterID] = [.position, .size, .pitch, .grains, .mix, .filterFrequency, .reverbAmount]

    public func isFavorite(_ id: ParameterID) -> Bool { favorites.contains(id) }

    public func toggleFavorite(_ id: ParameterID) {
        if let index = favorites.firstIndex(of: id) { favorites.remove(at: index) } else { favorites.append(id) }
        store.save(favorites, key: PreferenceStore.favoritesKey)
    }

    /// Moves a favorite one place earlier (negative offset) or later (positive offset).
    public func moveFavorite(_ id: ParameterID, by offset: Int) {
        guard let index = favorites.firstIndex(of: id) else { return }
        let target = min(max(index + offset, 0), favorites.count - 1)
        favorites.swapAt(index, target)
        store.save(favorites, key: PreferenceStore.favoritesKey)
    }

    /// Sets a parameter from the UI and transmits it (throttled).
    public func setValue(_ id: ParameterID, _ value: UInt8) {
        guard isSendable(id) else { return }
        let clamped = min(value, 127)
        guard clamped != state.value(id) || state.origin(id) != .app else { return }
        state.applyLocal(id, clamped)
        lastTouched = (id, .app)
        engine.sendCC(channel: settings.wireChannel, controller: ParameterRegistry.definition(id).cc, value: clamped)
        scheduleStateSave()
    }

    /// Chooses an option of a discrete parameter by band index.
    public func selectOption(_ id: ParameterID, index: Int) {
        let bands = ParameterRegistry.definition(id).bands
        guard bands.indices.contains(index) else { return }
        setValue(id, bands[index].sendValue)
    }

    /// Resets a parameter to its neutral value.
    public func reset(_ id: ParameterID) { setValue(id, ParameterRegistry.definition(id).defaultValue) }

    /// Transmits every non-toggle, non-reserved value, taking control of all knobs.
    public func sendAllValues() {
        for definition in ParameterRegistry.all
        where definition.provenance.isManualDocumented && !definition.isToggle && definition.id != .mpeTimbre {
            let value = state.value(definition.id)
            state.applyLocal(definition.id, value)
            engine.invalidate(channel: settings.wireChannel, controller: definition.cc)
            engine.sendCC(channel: settings.wireChannel, controller: definition.cc, value: value)
        }
        scheduleStateSave()
    }

    // MARK: - Monitor & diagnostics

    public func clearMonitor() { monitor.clear() }

    public func resetDiagnostics() {
        engine.resetStatistics()
        heardChannels.removeAll()
        statistics = MIDIStatistics()
    }

    /// Adopts the channel most EVIL PET CCs were heard on.
    public func adoptHeardChannel() {
        guard let best = heardChannels.max(by: { $0.value < $1.value })?.key else { return }
        settings.channel = Int(best) + 1
    }

    func log(_ direction: MonitorEntry.Direction, _ text: String) {
        guard !monitorPaused else { return }
        monitor.append(direction, text)
    }

    // MARK: - Inbound / outbound

    private func handleInbound(_ batch: [MIDIEngine.Inbound]) {
        lastReceive = Date()
        var ignoredChannel = 0
        var unmapped = 0
        for item in batch {
            switch item {
            case .echo(let message):
                log(.echo, message.summary)
            case .message(let message):
                noteHeardChannel(message)
                switch InboundRouter.route(message, channel: settings.wireChannel, anyChannel: settings.receiveAnyChannel) {
                case .parameter(let id, let value):
                    state.applyRemote(id, value)
                    lastTouched = (id, .hardware)
                    log(.incoming, message.summary)
                case .wrongChannel:
                    ignoredChannel += 1
                    log(.ignored, message.summary + "  (other channel)")
                case .unmappedCC:
                    unmapped += 1
                    log(.ignored, message.summary + "  (not an EVIL PET CC)")
                case .channelMode, .monitorOnly:
                    if !message.isRealtime { log(.incoming, message.summary) }
                }
            }
        }
        if ignoredChannel + unmapped > 0 { engine.count(ignoredChannel: ignoredChannel, unmappedCC: unmapped) }
        scheduleStateSave()
    }

    private func handleOutbound(_ messages: [MIDIMessage]) {
        lastTransmit = Date()
        let destination = connectedOutputName ?? "no output"
        for message in messages { log(.outgoing, "\(message.summary)  → \(destination)") }
    }

    private func noteHeardChannel(_ message: MIDIMessage) {
        guard case .controlChange(let channel, let cc, _) = message, ParameterRegistry.definition(forCC: cc) != nil else { return }
        heardChannels[channel, default: 0] += 1
    }

    private func refreshStatistics() {
        let latest = engine.statistics()
        if latest != statistics { statistics = latest }
    }

    // MARK: - Persistence

    private func settingsDidChange(from old: MIDISettings) {
        let valid = settings.validated()
        guard valid == settings else {
            settings = valid
            return
        }
        store.save(settings, key: PreferenceStore.settingsKey)
        if old.throttleMilliseconds != settings.throttleMilliseconds || old.echoWindowMilliseconds != settings.echoWindowMilliseconds {
            engine.configure(throttleInterval: settings.throttleMilliseconds / 1000, echoWindow: settings.echoWindowMilliseconds / 1000)
        }
        if old.useVirtualDevice != settings.useVirtualDevice { startTransport() }
        if old.channel != settings.channel { state.invalidateOrigins() }
    }

    private func scheduleStateSave() {
        saveWork?.cancel()
        let snapshot = state.values
        let store = self.store
        let work = DispatchWorkItem { store.save(snapshot, key: PreferenceStore.lastStateKey) }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
}
