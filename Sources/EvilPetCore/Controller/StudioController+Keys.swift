import Foundation

/// Panel keys and encoder. Only documented MIDI behaviour is transmitted.
extension StudioController {
    /// MIDI note 60. The manual calls this the PLAY key, but hardware testing on fw 1.63 showed
    /// an incoming note 60 does NOT engage the PLAY transport (it only pitches the granular voice).
    /// The transport is driven by CC58 instead (`play(pressed:)`). Kept for `panic()`.
    public static let playNote: UInt8 = 60

    /// The best-known state of a level-CC key (PLAY, RECORD, BYPASS); `.unknown` for others.
    public func keyState(_ key: PanelKey) -> KeyStateReading {
        key.parameter.map { keyStates.reading($0) } ?? .unknown
    }

    /// PLAY pressed or released. Sends CC58 (the firmware's play trigger). In latch mode a press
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

    private func setPlay(_ on: Bool) {
        let ch = settings.wireChannel
        state.applyLocal(.playEnable, ValueCodec.toggleValue(on))
        keyStates.request(.playEnable, on)
        lastTouched = (.playEnable, .app)
        // Deliberate, documented order. PLAY: resume transport (Continue, no channel), engage the
        // play trigger (CC58, the verified control), then the manual play note (note 60, preserved).
        // STOP: release the note, release play (CC58=0), then halt transport (Stop, no channel).
        // A note still held from an earlier PLAY (the device may have stopped on its own) is
        // released first so note 60 is never stacked.
        var sequence: [MIDIMessage] = []
        if on {
            if playHeld { sequence.append(.noteOff(channel: ch, note: Self.playNote, velocity: 0)) }
            sequence += [.continueClock,
                         .controlChange(channel: ch, controller: 58, value: 127),
                         .noteOn(channel: ch, note: Self.playNote, velocity: UInt8(settings.playVelocity))]
        } else {
            sequence = [.noteOff(channel: ch, note: Self.playNote, velocity: 0),
                        .controlChange(channel: ch, controller: 58, value: 0),
                        .stop]
        }
        playHeld = on
        engine.sendNow(sequence)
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

    /// Sends the documented channel-mode panic messages, stops PLAY (CC58) and releases note 60.
    public func panic() {
        let channel = settings.wireChannel
        playHeld = false
        state.applyLocal(.playEnable, 0)
        keyStates.request(.playEnable, false)
        engine.sendNow([
            .controlChange(channel: channel, controller: 58, value: 0),
            .noteOff(channel: channel, note: Self.playNote, velocity: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allNotesOffCC, value: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allSoundOffCC, value: 0),
        ])
    }
}
