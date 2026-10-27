/// MIDI 1.0 messages the app sends or understands. Channels are 0-based (0 = MIDI ch 1).
public enum MIDIMessage: Equatable, Sendable {
    case controlChange(channel: UInt8, controller: UInt8, value: UInt8)
    case noteOn(channel: UInt8, note: UInt8, velocity: UInt8)
    case noteOff(channel: UInt8, note: UInt8, velocity: UInt8)
    case programChange(channel: UInt8, program: UInt8)
    case pitchBend(channel: UInt8, value: UInt16)
    case channelPressure(channel: UInt8, pressure: UInt8)
    case polyPressure(channel: UInt8, note: UInt8, pressure: UInt8)
    case clock, start, continueClock, stop, activeSensing, systemReset
    /// Any other complete message, kept for the monitor.
    case other([UInt8])

    /// Standard channel-mode controllers documented as handled ("shuts off the voices").
    public static let allSoundOffCC: UInt8 = 120
    public static let resetAllControllersCC: UInt8 = 121
    public static let allNotesOffCC: UInt8 = 123

    public var channel: UInt8? {
        switch self {
        case .controlChange(let c, _, _), .noteOn(let c, _, _), .noteOff(let c, _, _),
             .programChange(let c, _), .pitchBend(let c, _), .channelPressure(let c, _),
             .polyPressure(let c, _, _):
            return c
        default:
            return nil
        }
    }

    public var isRealtime: Bool {
        switch self {
        case .clock, .start, .continueClock, .stop, .activeSensing, .systemReset: return true
        default: return false
        }
    }

    /// Wire bytes for this message.
    public var bytes: [UInt8] {
        switch self {
        case .controlChange(let c, let cc, let v): return [0xB0 | (c & 0x0F), cc & 0x7F, v & 0x7F]
        case .noteOn(let c, let n, let v): return [0x90 | (c & 0x0F), n & 0x7F, v & 0x7F]
        case .noteOff(let c, let n, let v): return [0x80 | (c & 0x0F), n & 0x7F, v & 0x7F]
        case .programChange(let c, let p): return [0xC0 | (c & 0x0F), p & 0x7F]
        case .pitchBend(let c, let v): return [0xE0 | (c & 0x0F), UInt8(v & 0x7F), UInt8((v >> 7) & 0x7F)]
        case .channelPressure(let c, let p): return [0xD0 | (c & 0x0F), p & 0x7F]
        case .polyPressure(let c, let n, let p): return [0xA0 | (c & 0x0F), n & 0x7F, p & 0x7F]
        case .clock: return [0xF8]
        case .start: return [0xFA]
        case .continueClock: return [0xFB]
        case .stop: return [0xFC]
        case .activeSensing: return [0xFE]
        case .systemReset: return [0xFF]
        case .other(let bytes): return bytes
        }
    }

    /// Human-readable monitor line, channels shown 1-based.
    public var summary: String {
        switch self {
        case .controlChange(let c, let cc, let v):
            let name = ParameterRegistry.definition(forCC: cc)?.name ?? channelModeName(cc) ?? "—"
            return "CC  ch\(c + 1)  #\(cc) = \(v)  \(name)"
        case .noteOn(let c, let n, let v): return "NOTE ON  ch\(c + 1)  \(n) vel \(v)"
        case .noteOff(let c, let n, let v): return "NOTE OFF ch\(c + 1)  \(n) vel \(v)"
        case .programChange(let c, let p): return "PROG ch\(c + 1)  \(p)"
        case .pitchBend(let c, let v): return "BEND ch\(c + 1)  \(Int(v) - 8192)"
        case .channelPressure(let c, let p): return "PRESS ch\(c + 1)  \(p)"
        case .polyPressure(let c, let n, let p): return "POLY ch\(c + 1)  \(n) = \(p)"
        case .clock: return "CLOCK"
        case .start: return "START"
        case .continueClock: return "CONTINUE"
        case .stop: return "STOP"
        case .activeSensing: return "ACTIVE SENSING"
        case .systemReset: return "RESET"
        case .other(let bytes): return "RAW " + bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        }
    }

    private func channelModeName(_ cc: UInt8) -> String? {
        switch cc {
        case Self.allSoundOffCC: return "All Sound Off"
        case Self.resetAllControllersCC: return "Reset All Controllers"
        case Self.allNotesOffCC: return "All Notes Off"
        default: return nil
        }
    }
}
