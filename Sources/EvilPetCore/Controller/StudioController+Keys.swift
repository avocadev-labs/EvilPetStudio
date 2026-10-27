import Foundation

/// Panel keys and encoder. Only documented MIDI behaviour is transmitted.
extension StudioController {
    /// The PLAY key equals MIDI note 60 (manual: "corresponds to a fixed C3 MIDI note number 60").
    public static let playNote: UInt8 = 60

    /// PLAY pressed or released. In latch mode a press toggles the held note.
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
        let channel = settings.wireChannel
        engine.sendNow([on
            ? .noteOn(channel: channel, note: Self.playNote, velocity: UInt8(settings.playVelocity))
            : .noteOff(channel: channel, note: Self.playNote, velocity: 0)])
    }

    /// RECORD key: CC69 (0…63 off, 64…127 on).
    public var recordActive: Bool { ValueCodec.isOn(state.value(.recordEnable)) }

    public func toggleRecord() {
        setValue(.recordEnable, ValueCodec.toggleValue(!recordActive))
    }

    /// BYPASS key: CC59 is only "reserved" in release notes, so this needs the opt-in.
    public var bypassAvailable: Bool { settings.enableReservedCCs }

    public func toggleBypass() {
        guard bypassAvailable else { return }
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

    /// Sends the documented channel-mode panic messages and releases the PLAY note.
    public func panic() {
        let channel = settings.wireChannel
        playHeld = false
        engine.sendNow([
            .noteOff(channel: channel, note: Self.playNote, velocity: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allNotesOffCC, value: 0),
            .controlChange(channel: channel, controller: MIDIMessage.allSoundOffCC, value: 0),
        ])
    }
}
