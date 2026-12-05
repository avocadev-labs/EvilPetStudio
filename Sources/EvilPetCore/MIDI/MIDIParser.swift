/// Incremental MIDI 1.0 byte-stream parser with running status. Realtime bytes may appear
/// between data bytes and are emitted immediately, as the spec requires.
public struct MIDIParser: Sendable {
    private var status: UInt8 = 0
    private var data: [UInt8] = []
    private var sysex: [UInt8]?

    public init() {}

    /// Feeds bytes and returns every message completed by them.
    public mutating func feed(_ bytes: [UInt8]) -> [MIDIMessage] {
        var out: [MIDIMessage] = []
        for byte in bytes {
            if let message = consume(byte) { out.append(message) }
        }
        return out
    }

    private mutating func consume(_ byte: UInt8) -> MIDIMessage? {
        if byte >= 0xF8 { return Self.realtime(byte) }
        if byte == 0xF0 {
            sysex = [byte]
            return nil
        }
        if var buffer = sysex {
            if byte & 0x80 == 0 {
                buffer.append(byte)
                sysex = buffer
                return nil
            }
            sysex = nil
            if byte == 0xF7 { return .other(buffer + [byte]) }
            // Any other status byte aborts the SysEx and is processed normally below.
        }
        if byte & 0x80 != 0 {
            status = byte
            data.removeAll(keepingCapacity: true)
            return byte >= 0xF0 ? systemCommon(byte) : nil
        }
        guard status != 0, status < 0xF0 else { return nil }
        data.append(byte)
        guard data.count == Self.dataLength(status) else { return nil }
        let message = Self.channelMessage(status: status, data: data)
        data.removeAll(keepingCapacity: true)
        return message
    }

    private mutating func systemCommon(_ byte: UInt8) -> MIDIMessage? {
        // System common messages cancel running status; tune request has no data.
        status = 0
        return byte == 0xF6 ? .other([byte]) : nil
    }

    static func dataLength(_ status: UInt8) -> Int {
        switch status & 0xF0 {
        case 0xC0, 0xD0: return 1
        default: return 2
        }
    }

    static func channelMessage(status: UInt8, data: [UInt8]) -> MIDIMessage {
        let channel = status & 0x0F
        switch status & 0xF0 {
        case 0x80: return .noteOff(channel: channel, note: data[0], velocity: data[1])
        case 0x90:
            // Note On with velocity 0 is a Note Off by convention.
            return data[1] == 0
                ? .noteOff(channel: channel, note: data[0], velocity: 0)
                : .noteOn(channel: channel, note: data[0], velocity: data[1])
        case 0xA0: return .polyPressure(channel: channel, note: data[0], pressure: data[1])
        case 0xB0: return .controlChange(channel: channel, controller: data[0], value: data[1])
        case 0xC0: return .programChange(channel: channel, program: data[0])
        case 0xD0: return .channelPressure(channel: channel, pressure: data[0])
        default: return .pitchBend(channel: channel, value: UInt16(data[0]) | UInt16(data[1]) << 7)
        }
    }

    static func realtime(_ byte: UInt8) -> MIDIMessage {
        switch byte {
        case 0xF8: return .clock
        case 0xFA: return .start
        case 0xFB: return .continueClock
        case 0xFC: return .stop
        case 0xFE: return .activeSensing
        case 0xFF: return .systemReset
        default: return .other([byte])
        }
    }
}
