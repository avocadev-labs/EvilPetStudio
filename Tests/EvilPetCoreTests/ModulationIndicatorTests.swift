@testable import EvilPetCore
import Foundation
import Testing

/// The knob modulation LED reflects saved assignments of the shown LFO, layer by layer.
struct ModulationIndicatorTests {
    private let position = PanelLayout.allKnobs.first { $0.primaryLabel == "POSITION" }!

    private func lfo(_ assignments: [ModAssignment]) -> SoftwareLFO {
        var lfo = SoftwareLFO()
        lfo.assignments = assignments
        return lfo
    }

    @Test func depthLabelIsSignedWholePercent() {
        #expect(ModAssignment(destination: .position, depthPercent: 50).depthLabel == "+50%")
        #expect(ModAssignment(destination: .position, depthPercent: -30).depthLabel == "-30%")
        #expect(ModAssignment(destination: .position, depthPercent: 0).depthLabel == "+0%")
    }

    @Test func assignmentsSortInKnobOrderPrimaryFirst() {
        let ids: [ParameterID] = [.shape, .reverbTail, .attack, .grains, .spread, .position, .filterFrequency]
        #expect(PanelLayout.sortedByKnob(ids) { $0 } == [.position, .spread, .grains, .shape, .attack, .filterFrequency, .reverbTail])
    }

    @Test func layersMapToBlueRedSplitAndGrey() {
        #expect(ModulationIndicator.of(position, in: lfo([])) == .none)
        #expect(ModulationIndicator.of(position, in: lfo([ModAssignment(destination: .position)])) == .primary)
        #expect(ModulationIndicator.of(position, in: lfo([ModAssignment(destination: .spread)])) == .secondary)
        let both = lfo([ModAssignment(destination: .position, depthPercent: 30), ModAssignment(destination: .spread, depthPercent: -70)])
        #expect(ModulationIndicator.of(position, in: both) == .both, "separate depths per layer")
    }

    @Test func zeroDepthDoesNotCount() {
        let zeroed = lfo([ModAssignment(destination: .position, depthPercent: 0), ModAssignment(destination: .spread)])
        #expect(ModulationIndicator.of(position, in: zeroed) == .secondary)
    }

    @Test func otherKnobsAssignmentsDoNotLight() {
        let size = PanelLayout.allKnobs.first { $0.primaryLabel == "SIZE" }!
        #expect(ModulationIndicator.of(size, in: lfo([ModAssignment(destination: .position)])) == .none)
    }

    @MainActor
    @Test func shiftLayerNeverChangesTheIndicator() {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = StudioController(store: PreferenceStore(defaults: defaults))
        let shown = { ModulationIndicator.of(position, in: controller.softwareLFOs[0]) }
        controller.assign(lfo: 0, to: .position)
        #expect(shown() == .primary, "POSITION only → blue")
        controller.shiftLatched = true
        #expect(shown() == .primary, "holding SHIFT changes nothing")
        controller.assign(lfo: 0, to: .spread)
        controller.shiftLatched = false
        #expect(shown() == .both, "POSITION + SPREAD → marble, whatever layer is visible")
    }
}
