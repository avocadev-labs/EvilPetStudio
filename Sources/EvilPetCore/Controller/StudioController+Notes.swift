import Foundation

/// Playing notes. The PET pitches its granular voice from MIDI notes; a note alone does not start
/// PLAY (hardware-verified 2026-10-28), so the keyboard is independent of the PLAY key.
extension StudioController {
    /// Sends a note on at the PLAY velocity. A note that is already held is not sent twice.
    /// - Parameter note: MIDI note number, 0–127.
    public func noteOn(_ note: UInt8) {
        guard note <= 127, !heldNotes.contains(note) else { return }
        guard canReachOutput else {
            functionStatus = "Note not sent: no MIDI output connected. Choose the PET's port in MIDI."
            log(.ignored, "Note \(note) not sent: no MIDI output")
            return
        }
        heldNotes.insert(note)
        engine.sendNow([.noteOn(channel: settings.wireChannel, note: note, velocity: UInt8(settings.playVelocity))])
    }

    /// Releases a note started with `noteOn`. Notes the keyboard does not hold are ignored.
    /// - Parameter note: MIDI note number, 0–127.
    public func noteOff(_ note: UInt8) {
        guard heldNotes.remove(note) != nil else { return }
        // PLAY's own note 60 stays down until STOP: the keyboard never cuts it short.
        guard !isHeldByPlay(note) else { return }
        engine.sendNow([.noteOff(channel: settings.wireChannel, note: note, velocity: 0)])
    }

    /// Releases every keyboard note, e.g. before the output changes or the window goes away.
    public func releaseAllNotes() {
        heldNotes.sorted().forEach(noteOff)
    }

    private func isHeldByPlay(_ note: UInt8) -> Bool {
        playHeld && settings.playbackMethod.usesPlayNote && note == Self.playNote
    }
}
