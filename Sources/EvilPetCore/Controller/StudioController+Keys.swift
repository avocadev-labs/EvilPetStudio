import Foundation

/// Panel keys and encoder. Only documented MIDI behaviour is transmitted.
extension StudioController {
    /// MIDI note 60. The manual calls this the PLAY key, but hardware testing on fw 1.63 showed
    /// an incoming note 60 does NOT engage the PLAY transport (it only pitches the granular voice).
    /// The transport is driven by CC58 instead (`play(pressed:)`). Kept for `panic()`.
    public static let playNote: UInt8 = 60

    /// PLAY pressed or released. Sends CC58 (the firmware's play trigger). In latch mode a press
    /// toggles play; in momentary mode play follows the press.
    public func play(pressed: Bool) {
        if playLatch {
            guard pressed else { return }
            setPlay(!playHeld)
        } else {
            setPlay(pressed)
        }
    }

    private func setPlay(_ on: Bool) {
        guard on != playHeld else { return }
        playHeld = on
        let ch = settings.wireChannel
        // Reflect the play state locally (CC58 is the effective play trigger).
        state.applyLocal(.playEnable, ValueCodec.toggleValue(on))
        lastTouched = (.playEnable, .app)
        // Deliberate, documented order. PLAY: resume transport (Continue, no channel), engage the
        // play trigger (CC58, the verified control), then the manual play note (note 60, preserved).
        // STOP: release the note, release play (CC58=0), then halt transport (Stop, no channel).
        let sequence: [MIDIMessage] = on
            ? [.continueClock,
               .controlChange(channel: ch, controller: 58, value: 127),
               .noteOn(channel: ch, note: Self.playNote, velocity: UInt8(settings.playVelocity))]
            : [.noteOff(channel: ch, note: Self.playNote, velocity: 0),
               .controlChange(channel: ch, controller: 58, value: 0),
               .stop]
        engine.sendNow(sequence)
    }

    /// RECORD key: CC69, documented polarity 0…63 = off, 64…127 = on (verified against the device,
    /// which transmits 127 for on / 0 for off — no inversion). Tri-state so the UI never claims a
    /// state it has not confirmed.
    public enum RecordState { case unknown, on, off }

    /// The record state, or `.unknown` until the app has sent or the hardware has reported CC69.
    public var recordState: RecordState {
        guard state.origin(.recordEnable) != .unknown else { return .unknown }
        return ValueCodec.isOn(state.value(.recordEnable)) ? .on : .off
    }

    /// Whether record is confirmed on. `.unknown` counts as not-on for the latch's toggle base.
    public var recordActive: Bool { recordState == .on }

    public func toggleRecord() {
        setValue(.recordEnable, ValueCodec.toggleValue(!recordActive))
    }

    /// BYPASS key: CC59, confirmed in the fw 1.63 CC map. Always available (polarity: >63 = on).
    public var bypassAvailable: Bool { true }

    public func toggleBypass() {
        bypassActive.toggle()
        setValue(.bypassEnable, ValueCodec.toggleValue(bypassActive))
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
        engine.sendNow([
            .controlChange(channel: channel, controller: 58, value: 0),
            .noteOff(channel: channel, note: Self.playNote, velocity: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allNotesOffCC, value: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allSoundOffCC, value: 0),
        ])
    }
}
