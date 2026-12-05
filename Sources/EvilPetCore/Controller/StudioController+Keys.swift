import Foundation

/// Panel keys and encoder. Only documented MIDI behaviour is transmitted.
extension StudioController {
    /// MIDI note 60, held by the CC58 playback method. Kept for `panic()`.
    public static let playNote: UInt8 = PlaybackMethod.playNote

    /// The best-known state of a level-CC key (PLAY, RECORD, BYPASS); `.unknown` for others.
    public func keyState(_ key: PanelKey) -> KeyStateReading {
        key.parameter.map { keyStates.reading($0) } ?? .unknown
    }

    /// PLAY pressed or released. Sends the selected `PlaybackMethod`. In latch mode a press
    /// sets the opposite of the best-known play state; in momentary mode play follows the press.
    public func play(pressed: Bool) {
        if playLatch {
            guard pressed else { return }
            setPlay(keyState(.play).toggledTarget)
        } else {
            // Momentary: a repeated press or release with no change sends nothing (as before
            // 30fe963), so one click is exactly one PLAY and one STOP.
            guard pressed != playHeld else { return }
            setPlay(pressed)
        }
    }

    /// SPACE: starts PLAY when the best-known state is off (or unknown), stops it otherwise, in latch
    /// and momentary mode alike, so one tap is one PLAY or one STOP.
    public func togglePlay() { setPlay(keyState(.play).toggledTarget) }

    /// One PLAY or STOP with exactly one method (`settings.playbackMethod`), never both, so a fw 1.72
    /// PET with RX TRANSPORT ON is not triggered twice. Continue (0xFB) is never sent: undocumented.
    private func setPlay(_ on: Bool) {
        let word = on ? "PLAY" : "STOP"
        guard canReachOutput else {
            // Nothing can leave the Mac, so nothing is requested: the key keeps its last known state.
            functionStatus = "\(word) not sent: no MIDI output connected. Choose the PET's port in MIDI."
            log(.ignored, "\(word) not sent: no MIDI output")
            return
        }
        let method = settings.playbackMethod
        state.applyLocal(.playEnable, ValueCodec.toggleValue(on))
        keyStates.request(.playEnable, on)
        lastTouched = (.playEnable, .app)
        // A note 60 still held from an earlier PLAY (the device may have stopped on its own) is
        // released first so it is never stacked.
        let sequence = method.messages(on: on, channel: settings.wireChannel,
                                       velocity: UInt8(settings.playVelocity), releaseHeldNote: playHeld)
        playHeld = on
        engine.sendNow(sequence)
        // Sent is not confirmed: the PET acknowledges nothing it receives.
        functionStatus = "\(word) sent: \(method.sentSummary(on: on)). Not confirmed: the LED turns green or grey "
            + "only when the PET itself reports PLAY."
    }

    /// RECORD key: CC69, > 63 = on. A click sends the absolute opposite of the best-known state.
    public func toggleRecord() { sendLevel(.recordEnable, keyState(.record).toggledTarget) }

    /// BYPASS key: CC59, confirmed in the fw 1.63 CC map. Always available (> 63 = on).
    public var bypassAvailable: Bool { true }

    public func toggleBypass() { sendLevel(.bypassEnable, keyState(.bypass).toggledTarget) }

    /// One click on a level-CC key from anywhere in the UI (keycap, Control Surface, settings).
    /// PLAY behaves like its latched key here, whatever the keycap mode.
    public func activate(_ key: PanelKey) {
        switch key {
        case .play: setPlay(keyState(.play).toggledTarget)
        case .record: toggleRecord()
        case .bypass: toggleBypass()
        default: break
        }
    }

    /// Sends an explicit ON or OFF for a level-CC key, regardless of what the app believes.
    public func send(_ key: PanelKey, on: Bool) {
        switch key {
        case .play: setPlay(on)
        case .record: sendLevel(.recordEnable, on)
        case .bypass: sendLevel(.bypassEnable, on)
        default: break
        }
    }

    /// The user reports what the hardware shows. Nothing is sent and nothing becomes CONFIRMED.
    public func align(_ key: PanelKey, on: Bool) {
        guard let id = key.parameter else { return }
        keyStates.align(id, on)
    }

    /// Resync: the EVIL PET cannot be queried (no state dump, no SysEx, no request CC), so this
    /// forgets every assumption about PLAY / RECORD / BYPASS and sends nothing.
    public func resyncKeyStates() {
        keyStates.reset()
        log(.ignored, "Resync: PLAY / RECORD / BYPASS set to UNKNOWN (the device cannot be queried; nothing sent)")
    }

    /// Transmits a level-CC key's absolute value. Unlike `setValue`, never skipped as unchanged:
    /// the app's own copy of these values says nothing about the hardware.
    private func sendLevel(_ id: ParameterID, _ on: Bool) {
        let value = ValueCodec.toggleValue(on)
        state.applyLocal(id, value)
        keyStates.request(id, on)
        lastTouched = (id, .app)
        let cc = ParameterRegistry.definition(id).cc
        engine.invalidate(channel: settings.wireChannel, controller: cc)
        engine.sendCC(channel: settings.wireChannel, controller: cc, value: value)
    }

    /// Rotates the encoder: moves the Program Change target without sending.
    public func turnEncoder(by steps: Int) {
        programIndex = min(max(programIndex + steps, 0), 127)
    }

    /// Clicks the encoder: sends Program Change. Per fw v1.56 notes the device loads the preset
    /// at that file index in the directory of the last loaded preset.
    public func clickEncoder() {
        engine.sendNow([.programChange(channel: settings.wireChannel, program: UInt8(programIndex))])
        lastSentProgram = programIndex
    }

    /// Cycles the LFO the LFO SPEED/type knob addresses (app-side, like LFO SELECT).
    public func cycleLFO() { lfoSelection = lfoSelection.next }

    /// Sends the documented channel-mode panic messages, a STOP with the selected playback method,
    /// and a note 60 release.
    public func panic() {
        let channel = settings.wireChannel
        let method = settings.playbackMethod
        let stop = method.messages(on: false, channel: channel, velocity: 0, releaseHeldNote: false)
        let noteRelease: [MIDIMessage] = method.usesPlayNote ? [] : [.noteOff(channel: channel, note: Self.playNote, velocity: 0)]
        playHeld = false
        heldNotes.removeAll()  // All Notes Off below covers them
        state.applyLocal(.playEnable, 0)
        keyStates.request(.playEnable, false)
        engine.sendNow(stop + noteRelease + [
            .controlChange(channel: channel, controller: MIDIMessage.allNotesOffCC, value: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allSoundOffCC, value: 0),
        ])
    }
}
