/// Converts between Universal MIDI Packet words (MIDI 1.0 protocol, as delivered by
/// CoreMIDI's MIDIEventList API) and `MIDIMessage`. Pure, so it is unit-testable.
public enum UMPCodec {
    /// Decodes a sequence of 32-bit UMP words. SysEx and MIDI 2.0 packets are skipped
    /// because the EVIL PET documents no SysEx and speaks MIDI 1.0 only.
    public static func decode(_ words: [UInt32]) -> [MIDIMessage] {
        var out: [MIDIMessage] = []
        var index = 0
        while index < words.count {
            let word = words[index]
            let type = word >> 28
            index += packetLength(type: type)
            switch type {
            case 0x1:
                let status = UInt8((word >> 16) & 0xFF)
                out.append(status >= 0xF8 ? MIDIParser.realtime(status) : .other(systemBytes(word)))
            case 0x2:
                let status = UInt8((word >> 16) & 0xFF)
                let data = [UInt8((word >> 8) & 0x7F), UInt8(word & 0x7F)]
                out.append(MIDIParser.channelMessage(status: status, data: data))
            default:
                continue
            }
        }
        return out
    }

    /// Encodes a MIDI 1.0 message as one UMP word (group 0), or nil for SysEx/raw bytes.
    public static func encode(_ message: MIDIMessage) -> UInt32? {
        let bytes = message.bytes
        guard let status = bytes.first else { return nil }
        if status >= 0xF0 {
            guard status >= 0xF8 else { return nil }
            return 0x1000_0000 | UInt32(status) << 16
        }
        let first = bytes.count > 1 ? UInt32(bytes[1]) : 0
        let second = bytes.count > 2 ? UInt32(bytes[2]) : 0
        return 0x2000_0000 | UInt32(status) << 16 | first << 8 | second
    }

    private static func systemBytes(_ word: UInt32) -> [UInt8] {
        [UInt8((word >> 16) & 0xFF), UInt8((word >> 8) & 0x7F), UInt8(word & 0x7F)]
    }

    /// Words per packet by UMP message type (M2-104-UM table).
    private static func packetLength(type: UInt32) -> Int {
        switch type {
        case 0x0, 0x1, 0x2, 0x6, 0x7: return 1
        case 0x3, 0x4, 0x8, 0x9, 0xA: return 2
        case 0xB, 0xC: return 3
        default: return 4
        }
    }
}
