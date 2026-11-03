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
    /// SHIFT layer latched by the virtual SHIFT button (a click toggles it).
    @Published public var shiftLatched = false
    /// SHIFT layer held momentarily by the keyboard Shift key.
    @Published public var shiftKeyHeld = false
    /// Effective SHIFT: the virtual latch OR the keyboard Shift key held.
    public var shiftActive: Bool { shiftLatched || shiftKeyHeld }
    @Published public var lfoSelection: LFOSelection = .lfo1
    /// Parameter most recently changed from either side, for the OLED readout.
    @Published public internal(set) var lastTouched: (id: ParameterID, origin: ValueOrigin)?
    @Published public internal(set) var lastTransmit: Date?
    @Published public internal(set) var lastReceive: Date?
    /// Adapter / EVIL PET presence, re-evaluated on port changes, received MIDI and the stats timer.
    @Published public internal(set) var presence = ConnectionPresence.disconnected
    /// Whether the last message from the PET's port was the PET's own or a THRU echo of an app send.
    @Published public internal(set) var lastHeardWasEcho = false
    /// When the adapter's ports last came online; earlier messages do not prove the current link.
    var adapterOnlineSince: Date?
    @Published public internal(set) var monitor = MonitorLog()
    @Published public var monitorPaused = false
    @Published public internal(set) var statistics = MIDIStatistics()
    /// Channels (0-based) on which EVIL PET CCs were heard, with counts. Used by the probe.
    @Published public internal(set) var heardChannels: [UInt8: Int] = [:]
    @Published public internal(set) var sources: [MIDIEndpointInfo] = []
    @Published public internal(set) var destinations: [MIDIEndpointInfo] = []
    @Published public internal(set) var transportError: String?
    /// True while the app holds note 60 (sent with PLAY). Not the play state: see `keyState(.play)`.
    @Published public internal(set) var playHeld = false
    /// PLAY key mode, stored in `settings` so it survives relaunches.
    public var playLatch: Bool {
        get { settings.playLatch }
        set { settings.playLatch = newValue }
    }

    /// True only while the device has confirmed PLAY on (derived from `keyStates`).
    @Published public internal(set) var playbackActive = false
    /// The last incoming message and when it arrived, for menu-bar activity pulses.
    @Published public internal(set) var lastIncoming: (summary: String, at: Date)?
    /// True while a "Learn PLAY" pass is waiting for the next hardware message.
    @Published public internal(set) var isLearningPlay = false

    // MARK: Function keys (RANDOM / INIT)

    /// Parameters the user has locked out of RANDOM and INIT.
    @Published public var functionLocks: Set<ParameterID> = []
    /// True when the last RANDOM / INIT / R.MOD / LFO CLEAR can be undone.
    @Published public internal(set) var canUndoFunction = false
    /// What the last function press did, in words (shown under the function keys). Says plainly
    /// when nothing reached the device, so a pressed-key animation is never mistaken for success.
    @Published public internal(set) var functionStatus: String?
    /// Snapshot captured before the last function action, for one-level undo.
    var functionUndoSnapshot: FunctionUndo?
    /// The action that captured `functionUndoSnapshot`, so a repeated SHIFT + CLEAR can restore it.
    var functionUndoAction: FunctionAction?
    /// Drag-to-assign lines for the selected software LFO are shown (LFO ASSIGN).
    @Published public var lfoAssignEditing = false
    /// The expression (CC1) panel is open (SHIFT + LFO ASSIGN, 1 s).
    @Published public var expressionPanelOpen = false
    /// The LFO the PET itself has selected, as revealed by its LFO SPEED / type knob CCs (76–78 /
    /// 81–83). Nil until such a knob moves; the PET reports nothing on an LFO SELECT press.
    @Published public internal(set) var hardwareLFOSeen: LFOSelection?

    // MARK: Software modulation (LFO ASSIGN alternative, editor-only)

    /// An app-generated LFO that sweeps one CC parameter. This is NOT the device's internal LFO
    /// routing (which has no MIDI command); it is clearly labelled editor-only in the UI.
    /// Three editor-only software LFOs. Each keeps its own settings and assignment list, so
    /// switching the selected LFO in the UI never disturbs the others.
    @Published public var softwareLFOs: [SoftwareLFO] = [SoftwareLFO(), SoftwareLFO(), SoftwareLFO()] {
        didSet {
            guard softwareLFOs != oldValue else { return }
            updateSoftwareMod()
            store.save(softwareLFOs, key: PreferenceStore.softwareLFOsKey)
        }
    }
    /// Which software LFO the panel is editing (0…2). It is the LFO SELECT choice, so the LFO SPEED
    /// knob and modulation assignment always address the same LFO.
    public var selectedSoftwareLFO: Int {
        get { lfoSelection.rawValue - 1 }
        set { lfoSelection = LFOSelection(rawValue: min(max(newValue, 0), 2) + 1) ?? .lfo1 }
    }

    /// The encoder-driven software Settings menu.
    @Published public var settingsMenuOpen = false
    @Published public var settingsIndex = 0
    /// Live signed modulation offset per parameter, shown on the knobs without changing the base.
    @Published public internal(set) var modOffsets: [ParameterID: Int] = [:]
    /// Measured tempo of incoming MIDI Clock, or nil when none is arriving.
    @Published public internal(set) var incomingBPM: Double?
    /// Sync status for the modulation panel.
    @Published public internal(set) var clockSyncStatus: ClockSyncStatus = .internalFree

    var modTimer: Timer?
    var modStartTime = Date()
    // Per-LFO integrated phase (0…1), advanced by elapsed time × frequency so a rate change never
    // jumps the phase. Shared by the modulation engine and the waveform preview.
    var lfoPhases: [Double] = [0, 0, 0]
    var lastModTick: Date?
    // Per-LFO last phase, for detecting the wrap that samples a new random (sample & hold) value.
    var lfoRandomValue: [Double] = [0, 0, 0]
    var lfoLastPhase: [Double] = [0, 0, 0]
    // Clock measurement.
    var lastClockPulse: Date?
    var lastClockReceived: Date?
    var clockIntervals: [Double] = []
    // Last value actually sent per modulated parameter, to avoid redundant MIDI traffic.
    var lastModSent: [ParameterID: UInt8] = [:]
    /// Requested vs device-reported state of the level-CC keys (PLAY, RECORD, BYPASS).
    /// The single source of truth for PLAY / RECORD / BYPASS (requested, reported, aligned).
    @Published public internal(set) var keyStates = KeyStateTracker() {
        didSet { playbackActive = keyStates.reading(.playEnable).indicator == .confirmedOn }
    }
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
    private var clockTimer: Timer?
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
            // PLAY / RECORD / BYPASS are hardware states that may have changed while the app was
            // closed: never restore them as if they were known.
            state.assume(saved.filter { PanelKey.key(for: $0.key) == nil })
        }
        if let lfos = store.load([SoftwareLFO].self, key: PreferenceStore.softwareLFOsKey), lfos.count == 3 {
            softwareLFOs = lfos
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
        updateClock()
        updateSoftwareMod()  // restored LFOs resume; `didSet` does not run inside init
    }

    /// Published for the Setup UI: whether the MIDI Clock generator is currently ticking.
    @Published public internal(set) var clockRunning = false

    /// Starts or stops the opt-in MIDI Clock generator to match the current settings. The clock
    /// ticks 24 PPQN to the connected output only; ticks are not logged to the monitor. This is a
    /// RunLoop timer, so it carries normal timer jitter — adequate for LFO sync, not sample-accurate.
    func updateClock() {
        clockTimer?.invalidate()
        clockTimer = nil
        clockRunning = false
        guard settings.sendMidiClock, !settings.useVirtualDevice else { return }
        let interval = 60.0 / (settings.clockBPM * 24.0)
        clockRunning = true
        clockTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.engine.sendNow([.clock], logged: false) }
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
        // PLAY (CC58) and BYPASS (CC59) are confirmed in the fw 1.63 CC map and verified against
        // the hardware, so they send without the reserved-CC opt-in. Other undocumented CCs stay gated.
        if id == .playEnable || id == .bypassEnable { return true }
        return ParameterRegistry.definition(id).group != .undocumented || settings.enableReservedCCs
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

    /// Forgets what the app knew about the device, e.g. after the port or channel changed.
    func invalidateDeviceState() {
        state.invalidateOrigins()
        keyStates.reset()
    }

    /// Sets a parameter from the UI and transmits it (throttled).
    public func setValue(_ id: ParameterID, _ value: UInt8) {
        guard isSendable(id) else { return }
        let clamped = min(value, 127)
        // Hardware-state keys always go through the key path (full PLAY sequence, never skipped).
        if let key = PanelKey.key(for: id) { return send(key, on: ValueCodec.isOn(clamped)) }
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
        lastHeardWasEcho = batch.allSatisfy { if case .echo = $0 { return true }; return false }
        refreshPresence()
        var ignoredChannel = 0
        var unmapped = 0
        for item in batch {
            switch item {
            case .echo(let message):
                log(.echo, message.summary)
            case .message(let message):
                if case .clock = message { observeClockPulse() }
                noteHeardChannel(message)
                observeForMenuBar(message)
                switch InboundRouter.route(message, channel: settings.wireChannel, anyChannel: settings.receiveAnyChannel) {
                case .parameter(let id, let value):
                    state.applyRemote(id, value)
                    // Echoes never reach here (EchoSuppressor), so this is a genuine device report.
                    if let key = PanelKey.key(for: id) { keyStates.report(id, KeyFeedbackPolarity.isOn(reported: value, for: key)) }
                    if let lfo = LFOSelection.owner(of: id) { hardwareLFOSeen = lfo }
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

    /// Starts a Learn PLAY pass: the next note/CC from the hardware becomes the PLAY trigger.
    public func beginLearnPlay() { isLearningPlay = true }

    /// Cancels a Learn PLAY pass without changing the stored trigger.
    public func cancelLearnPlay() { isLearningPlay = false }

    /// Clears the learned PLAY trigger; playback state then stays unknown (gray).
    public func clearLearnedPlay() {
        settings.learnedPlay = nil
    }

    /// Feeds every incoming (non-echo) message to the menu-bar layer: records the last
    /// message for activity pulses, captures the PLAY trigger during a learn pass, and
    /// updates `playbackActive` only when the learned PLAY message says so. Playback is
    /// never inferred from unrelated CC traffic.
    private func observeForMenuBar(_ message: MIDIMessage) {
        lastIncoming = (message.summary, Date())
        if isLearningPlay, let trigger = PlayTrigger.learn(from: message) {
            settings.learnedPlay = trigger
            isLearningPlay = false
            reportLearnedPlay(trigger, message)
            return
        }
        if let trigger = settings.learnedPlay { reportLearnedPlay(trigger, message) }
    }

    /// A learned PLAY message other than CC58 feeds the same key state; CC58 itself is already
    /// reported (with the shared polarity) by the inbound router.
    private func reportLearnedPlay(_ trigger: PlayTrigger, _ message: MIDIMessage) {
        guard !(trigger.kind == .controlChange && trigger.number == 58),
              let state = trigger.playbackState(for: message, anyChannel: settings.receiveAnyChannel) else { return }
        keyStates.report(.playEnable, state)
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
        refreshPresence()
    }

    /// Re-evaluates presence from CoreMIDI port state and received MIDI. Sends nothing.
    func refreshPresence(now: Date = Date()) {
        let online = adapterIsOnline
        if online, adapterOnlineSince == nil { adapterOnlineSince = now }
        if !online { adapterOnlineSince = nil }
        let next = ConnectionPresence.evaluate(adapterConnected: online, adapterSince: adapterOnlineSince,
                                               lastHeard: lastReceive, now: now)
        if next != presence { presence = next }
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
        if old.channel != settings.channel { invalidateDeviceState() }
        if old.sendMidiClock != settings.sendMidiClock || old.clockBPM != settings.clockBPM
            || old.useVirtualDevice != settings.useVirtualDevice {
            updateClock()
        }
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
