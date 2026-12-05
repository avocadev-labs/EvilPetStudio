import Foundation

/// How the app's PLAY / STOP reaches the EVIL PET. Exactly one method is used per action, so a
/// fw 1.72 PET with RX TRANSPORT ON never receives the same PLAY twice.
public enum PlaybackMethod: String, Codable, CaseIterable, Sendable {
    /// CC58 PLAY ENABLE (manual chart: 0…63 = OFF, 64…127 = ON) plus the PLAY note 60, as before
    /// fw 1.72. Works on every firmware with RECEIVE CC on.
    case playEnableCC
    /// MIDI realtime Start (0xFA) / Stop (0xFC). fw 1.72 release notes: "Added MIDI Start/Stop
    /// playback control. Enable MIDI > RX TRANSPORT > ON." Continue (0xFB) is not documented and
    /// is never sent.
    case midiTransport

    /// The messages for one PLAY (`on`) or STOP, in send order.
    /// - Parameters:
    ///   - on: true = PLAY, false = STOP.
    ///   - channel: 0-based channel for channel messages (realtime messages have none).
    ///   - velocity: velocity of the PLAY note (CC58 method only).
    ///   - releaseHeldNote: a note 60 from an earlier PLAY may still be held; release it first
    ///     (CC58 method only).
    /// - Returns: the messages to send.
    public func messages(on: Bool, channel: UInt8, velocity: UInt8, releaseHeldNote: Bool) -> [MIDIMessage] {
        switch self {
        case .midiTransport:
            return [on ? .start : .stop]
        case .playEnableCC:
            let cc = ParameterRegistry.definition(.playEnable).cc
            let noteOff = MIDIMessage.noteOff(channel: channel, note: Self.playNote, velocity: 0)
            guard on else { return [noteOff, .controlChange(channel: channel, controller: cc, value: 0)] }
            return (releaseHeldNote ? [noteOff] : [])
                + [.controlChange(channel: channel, controller: cc, value: 127),
                   .noteOn(channel: channel, note: Self.playNote, velocity: velocity)]
        }
    }

    /// Whether this method holds note 60 while playing.
    public var usesPlayNote: Bool { self == .playEnableCC }

    /// MIDI note 60. On fw 1.63 an incoming note 60 did not engage PLAY (it pitches the granular
    /// voice); it is kept in the CC58 method because existing setups rely on it.
    public static let playNote: UInt8 = 60

    /// Setup picker text.
    public var title: String {
        switch self {
        case .playEnableCC: return "CC58 PLAY ENABLE + note 60 (all firmware)"
        case .midiTransport: return "MIDI Start / Stop (fw 1.72+, RX TRANSPORT ON)"
        }
    }

    /// Short wire label for keycaps and the status line.
    public var wireLabel: String {
        switch self {
        case .playEnableCC: return "CC58"
        case .midiTransport: return "START/STOP"
        }
    }

    /// What one PLAY or STOP put on the wire, for the status line.
    public func sentSummary(on: Bool) -> String {
        switch self {
        case .playEnableCC: return on ? "CC58 = 127 + note 60" : "note 60 off + CC58 = 0"
        case .midiTransport: return on ? "MIDI Start (0xFA)" : "MIDI Stop (0xFC)"
        }
    }

    /// The one-line setup hint shown beside the picker.
    public var setupHint: String {
        switch self {
        case .playEnableCC:
            return "Needs MENU › MIDI › RECEIVE CC = ON on the PET."
        case .midiTransport:
            return "Needs firmware 1.72 or later and MENU › MIDI › RX TRANSPORT = ON on the PET. With RX TRANSPORT OFF, "
                + "the PET ignores Start/Stop, and the app can't tell because the PET never acknowledges. "
                + "Per the manual, Stop and Start also restart an LFO cycle that is synced to MIDI clock."
        }
    }
}
