import Foundation

/// A MIDI message learned from the hardware as the EVIL PET's PLAY indicator.
///
/// The PLAY message is never assumed: it is captured from the device during a
/// "Learn PLAY" pass (``StudioController/beginLearnPlay()``) and only then used to
/// drive the menu-bar playback state. Matching is pure so it can be unit-tested
/// without CoreMIDI.
public struct PlayTrigger: Codable, Equatable, Sendable {
    /// The kind of message that carries the playback state.
    public enum Kind: String, Codable, Sendable {
        /// A note (the app's own PLAY key is note 60); note-on starts, note-off stops.
        case note
        /// A control change; value `>= onThreshold` starts, below it stops.
        case controlChange
    }

    public var kind: Kind
    /// Note number (for `.note`) or controller number (for `.controlChange`).
    public var number: UInt8
    /// 0-based channel the message was learned on.
    public var channel: UInt8
    /// For `.controlChange`, the value at and above which playback is considered active.
    public var onThreshold: UInt8

    public init(kind: Kind, number: UInt8, channel: UInt8, onThreshold: UInt8 = 64) {
        self.kind = kind
        self.number = number
        self.channel = channel
        self.onThreshold = onThreshold
    }

    /// Whether `message` is the learned PLAY message, ignoring channel when `anyChannel`.
    public func matches(_ message: MIDIMessage, anyChannel: Bool) -> Bool {
        switch (kind, message) {
        case (.note, .noteOn(let ch, let note, _)), (.note, .noteOff(let ch, let note, _)):
            return note == number && (anyChannel || ch == channel)
        case (.controlChange, .controlChange(let ch, let cc, _)):
            return cc == number && (anyChannel || ch == channel)
        default:
            return false
        }
    }

    /// The playback state implied by a message that `matches`, or nil if it does not.
    public func playbackState(for message: MIDIMessage, anyChannel: Bool) -> Bool? {
        guard matches(message, anyChannel: anyChannel) else { return nil }
        switch message {
        case .noteOn(_, _, let velocity): return velocity > 0
        case .noteOff: return false
        case .controlChange(_, _, let value): return value >= onThreshold
        default: return nil
        }
    }

    /// Builds a trigger from the first message seen during a learn pass, or nil if the
    /// message type cannot carry a stable playback state (e.g. a bare knob jitter is a CC,
    /// which is allowed; realtime/clock and everything else is rejected).
    public static func learn(from message: MIDIMessage) -> PlayTrigger? {
        switch message {
        case .noteOn(let ch, let note, _), .noteOff(let ch, let note, _):
            return PlayTrigger(kind: .note, number: note, channel: ch)
        case .controlChange(let ch, let cc, _):
            return PlayTrigger(kind: .controlChange, number: cc, channel: ch)
        default:
            return nil
        }
    }

    /// Short human description for the popup.
    public var label: String {
        switch kind {
        case .note: return "Note \(number) ch\(channel + 1)"
        case .controlChange: return "CC\(number) ch\(channel + 1)"
        }
    }
}
