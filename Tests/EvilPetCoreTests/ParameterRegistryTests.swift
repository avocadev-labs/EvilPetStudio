@testable import EvilPetCore
import Testing

struct ParameterRegistryTests {
    @Test func everyParameterIsRegisteredExactlyOnce() {
        let ids = ParameterRegistry.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(Set(ids) == Set(ParameterID.allCases))
    }

    @Test func ccNumbersAreUnique() {
        let ccs = ParameterRegistry.all.map(\.cc)
        #expect(Set(ccs).count == ccs.count)
    }

    /// The manual's chart, verbatim (pp. 28–30).
    @Test(arguments: [
        (ParameterID.expression, 1), (.volume, 7), (.grainsVolume, 11), (.saturator, 39), (.mix, 40),
        (.diffuse, 41), (.spread, 42), (.cloud, 43), (.pitch, 44), (.detune, 45), (.grains, 46), (.shape, 47),
        (.position, 49), (.size, 50), (.sustainPedal, 64), (.recordEnable, 69), (.filterFrequency, 70),
        (.filterResonance, 71), (.release, 72), (.attack, 73), (.mpeTimbre, 74), (.decay, 75),
        (.lfo1Speed, 76), (.lfo2Speed, 77), (.lfo3Speed, 78), (.sustain, 79), (.filterType, 80),
        (.lfo1Type, 81), (.lfo2Type, 82), (.lfo3Type, 83), (.saturatorType, 84), (.overtoneVolume, 85),
        (.overtoneType, 86), (.reverbAmount, 91), (.reverbTone, 92), (.reverbTail, 93), (.reverbShimmer, 94),
        (.reverbType, 95), (.envelopeFilterModulation, 96),
    ] as [(ParameterID, Int)])
    func manualChartMapping(id: ParameterID, cc: Int) {
        let definition = ParameterRegistry.definition(id)
        #expect(Int(definition.cc) == cc)
        #expect(definition.provenance == .manualChart)
        #expect(ParameterRegistry.definition(forCC: UInt8(cc))?.id == id)
    }

    @Test func panelKeyCCsAreInTheManualChart() {
        // Official manual chart: 58 PLAY ENABLE, 59 BYPASS ENABLE, 69 RECORD ENABLE, 0…63 = OFF, 64…127 = ON.
        for (id, cc) in [(ParameterID.playEnable, 58), (.bypassEnable, 59), (.recordEnable, 69)] {
            let definition = ParameterRegistry.definition(id)
            #expect(Int(definition.cc) == cc && definition.provenance == .manualChart && definition.isToggle)
            #expect(definition.group != .undocumented)
        }
    }

    @Test func firmwareOnlyCCsAreMarked() {
        for (id, cc) in [(ParameterID.overdub, 87), (.radioTune, 97)] {
            let definition = ParameterRegistry.definition(id)
            #expect(Int(definition.cc) == cc)
            #expect(definition.provenance == .firmwareCode(version: "1.63"))
        }
    }

    @Test func unknownCCsAreNotMapped() {
        for cc: UInt8 in [0, 2, 10, 48, 51, 57, 60, 65, 88, 90, 98, 120, 127] {
            #expect(ParameterRegistry.definition(forCC: cc) == nil)
        }
    }

    @Test func discreteBandsCoverTheFullRangeWithoutOverlap() {
        for definition in ParameterRegistry.all where definition.isDiscrete {
            let bands = definition.bands
            #expect(bands.first?.range.lowerBound == 0, "\(definition.name)")
            #expect(bands.last?.range.upperBound == 127, "\(definition.name)")
            for (previous, next) in zip(bands, bands.dropFirst()) {
                #expect(Int(previous.range.upperBound) + 1 == Int(next.range.lowerBound), "\(definition.name) gap")
            }
            for band in bands {
                #expect(band.range.contains(band.sendValue), "\(definition.name) \(band.name)")
            }
        }
    }

    /// Exact boundaries from the fw 1.63 compare ladders.
    @Test func firmwareBandBoundaries() {
        func name(_ id: ParameterID, _ value: UInt8) -> String {
            let bands = ParameterRegistry.definition(id).bands
            return bands[ValueCodec.band(for: value, in: bands).index].name
        }
        #expect(name(.filterType, 25) == "Multimode")
        #expect(name(.filterType, 26) == "Low Pass")
        #expect(name(.filterType, 103) == "Band Pass")
        #expect(name(.filterType, 104) == "Comb")
        #expect(name(.saturatorType, 106) == "Bit Crusher")
        #expect(name(.saturatorType, 117) == "Flanger")
        #expect(name(.saturatorType, 118) == "Binaural")
        #expect(name(.lfo1Type, 8) == "Sine")
        #expect(name(.lfo1Type, 9) == "Triangle")
        #expect(name(.lfo2Type, 73) == "Square")
        #expect(name(.lfo3Type, 110) == "Envelope Follower")
        #expect(name(.overtoneType, 25) == "None")
        #expect(name(.overtoneType, 104) == "Square")
        #expect(name(.reverbType, 31) == "Plate L")
        #expect(name(.reverbType, 96) == "Plate S")
    }

    /// The app must send exactly what the device itself transmits for each option.
    @Test func sendValuesMatchDeviceTransmitTables() {
        #expect(ParameterRegistry.filterTypes.map(\.sendValue) == [10, 38, 64, 90, 114])
        #expect(ParameterRegistry.overtoneTypes.map(\.sendValue) == [12, 38, 64, 90, 112])
        #expect(ParameterRegistry.reverbTypes.map(\.sendValue) == [16, 48, 80, 112])
        #expect(ParameterRegistry.saturatorTypes.map(\.sendValue) == [10, 32, 54, 75, 96, 112, 123])
        #expect(ParameterRegistry.lfoTypes.map(\.sendValue) == [4, 28, 46, 64, 82, 100, 118])
    }

    @Test func panelHasTwelveKnobsWithDistinctLayers() {
        #expect(PanelLayout.allKnobs.count == 12)
        for slot in PanelLayout.allKnobs {
            #expect(slot.parameter(shift: false, lfo: .lfo1) != slot.parameter(shift: true, lfo: .lfo1))
        }
        let lfoKnob = PanelLayout.bottomRow[5]
        #expect(lfoKnob.parameter(shift: false, lfo: .lfo2) == .lfo2Speed)
        #expect(lfoKnob.parameter(shift: true, lfo: .lfo3) == .lfo3Type)
        #expect(PanelLayout.panelParameters.count == 28)
    }

    @Test func surfaceShowsEveryParameterOnce() {
        let shown = SurfaceLayout.sections.flatMap(\.parameters)
        #expect(shown.count == ParameterID.allCases.count)
        #expect(Set(shown) == Set(ParameterID.allCases))
    }

    @Test func capabilityMatrixHasAllThreeStatuses() {
        for status in CapabilityStatus.allCases {
            #expect(!CapabilityMatrix.rows(status).isEmpty)
        }
        let ids = CapabilityMatrix.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
