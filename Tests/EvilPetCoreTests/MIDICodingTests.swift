@testable import EvilPetCore
import Testing

struct MIDICodingTests {
    @Test func encodesChannelVoiceMessages() {
        #expect(MIDIMessage.controlChange(channel: 0, controller: 49, value: 64).bytes == [0xB0, 49, 64])
        #expect(MIDIMessage.controlChange(channel: 15, controller: 49, value: 200).bytes == [0xBF, 49, 0x48])
        #expect(MIDIMessage.noteOn(channel: 2, note: 60, velocity: 100).bytes == [0x92, 60, 100])
        #expect(MIDIMessage.programChange(channel: 0, program: 5).bytes == [0xC0, 5])
        #expect(MIDIMessage.pitchBend(channel: 0, value: 8192).bytes == [0xE0, 0x00, 0x40])
    }

    @Test func parsesRunningStatusAndInterleavedRealtime() {
        var parser = MIDIParser()
        let messages = parser.feed([0xB1, 49, 10, 0xF8, 50, 20, 0x90, 60, 0])
        #expect(messages == [
            .controlChange(channel: 1, controller: 49, value: 10),
            .clock,
            .controlChange(channel: 1, controller: 50, value: 20),
            .noteOff(channel: 0, note: 60, velocity: 0),
        ])
    }

    @Test func parsesSysExAndRecoversFromAbort() {
        var parser = MIDIParser()
        let sysex = parser.feed([0xF0, 0x7E, 0x01, 0xF7])
        #expect(sysex == [.other([0xF0, 0x7E, 0x01, 0xF7])])
        let recovered = parser.feed([0xF0, 0x01, 0xB0, 7, 100])
        #expect(recovered == [.controlChange(channel: 0, controller: 7, value: 100)])
    }

    @Test func dataBytesWithoutStatusAreIgnored() {
        var parser = MIDIParser()
        let messages = parser.feed([49, 64])
        #expect(messages.isEmpty)
    }

    @Test func umpRoundTrip() {
        let messages: [MIDIMessage] = [
            .controlChange(channel: 3, controller: 70, value: 127),
            .noteOn(channel: 0, note: 60, velocity: 1),
            .programChange(channel: 9, program: 42),
            .channelPressure(channel: 1, pressure: 77),
            .clock,
        ]
        let words = messages.compactMap(UMPCodec.encode)
        #expect(words.count == messages.count)
        #expect(UMPCodec.decode(words) == messages)
    }

    @Test func umpSkipsSysExAndMIDI2Packets() {
        let sysex7: [UInt32] = [0x3006_7E01, 0x0203_0000]
        let midi2: [UInt32] = [0x4090_3C00, 0xFFFF_0000]
        let cc = UMPCodec.encode(.controlChange(channel: 0, controller: 49, value: 1))!
        #expect(UMPCodec.decode(sysex7 + midi2 + [cc]) == [.controlChange(channel: 0, controller: 49, value: 1)])
        #expect(UMPCodec.encode(.other([0xF0, 0xF7])) == nil)
    }
}
