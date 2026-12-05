@testable import EvilPetCore
import Testing

struct ValueCodecTests {
    @Test func clampsAndRounds() {
        #expect(ValueCodec.clamp(-5) == 0)
        #expect(ValueCodec.clamp(200) == 127)
        #expect(ValueCodec.ccValue(normalized: 0.5) == 64)
        #expect(ValueCodec.ccValue(normalized: 1.7) == 127)
        #expect(ValueCodec.ccValue(normalized: .nan) == 0)
        #expect(ValueCodec.normalized(127) == 1)
    }

    @Test func toggleBoundaryIs64() {
        #expect(!ValueCodec.isOn(63))
        #expect(ValueCodec.isOn(64))
        #expect(ValueCodec.toggleValue(true) == 127)
        #expect(ValueCodec.toggleValue(false) == 0)
    }

    @Test func undocumentedGapUsesNearestBandAndFlagsIt() {
        let bands = [DiscreteBand("A", 0...8), DiscreteBand("B", 19...37)]
        #expect(ValueCodec.band(for: 10, in: bands) == .init(index: 0, isDocumented: false))
        #expect(ValueCodec.band(for: 17, in: bands) == .init(index: 1, isDocumented: false))
        #expect(ValueCodec.band(for: 19, in: bands) == .init(index: 1, isDocumented: true))
    }

    @Test func displayStrings() {
        let mix = ParameterRegistry.definition(.mix)
        #expect(ValueCodec.display(64, for: mix) == "0")
        #expect(ValueCodec.display(127, for: mix) == "+100")
        #expect(ValueCodec.display(0, for: mix) == "-100")
        #expect(ValueCodec.display(100, for: ParameterRegistry.definition(.volume)) == "100%")
        #expect(ValueCodec.display(127, for: ParameterRegistry.definition(.position)) == "100%")
        #expect(ValueCodec.display(70, for: ParameterRegistry.definition(.recordEnable)) == "ON")
        #expect(ValueCodec.display(80, for: ParameterRegistry.definition(.reverbType)) == "Room")
    }
}
