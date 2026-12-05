@testable import EvilPetCore
import Foundation
import Testing

/// Function keys, SHIFT combinations and software-LFO assignment (manual p. 10).
@MainActor
struct FunctionKeyTests {
    private func makeController(_ store: PreferenceStore? = nil) -> (StudioController, PreferenceStore, UserDefaults, String) {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let store = store ?? PreferenceStore(defaults: defaults)
        var settings = MIDISettings()
        settings.useVirtualDevice = true
        settings.throttleMilliseconds = 0
        store.save(settings, key: PreferenceStore.settingsKey)
        return (StudioController(store: store), store, defaults, suite)
    }

    private func drain(_ controller: StudioController) async {
        controller.engine.waitUntilIdle()
        try? await Task.sleep(nanoseconds: 30_000_000)
    }

    // MARK: Press timing and SHIFT

    @Test func pressKindCombinesShiftAndHold() {
        #expect(PressKind(shift: false, held: false) == .click)
        #expect(PressKind(shift: false, held: true) == .hold)
        #expect(PressKind(shift: true, held: false) == .shiftClick)
        #expect(PressKind(shift: true, held: true) == .shiftHold)
        #expect(PressKind.holdSeconds == 1.0, "manual: 1 second presses")
    }

    @Test func shiftCombinationsNeedTheOneSecondHold() {
        #expect(FunctionAction.action(for: .clear, .shiftHold) == .clearAllLFOs)
        #expect(FunctionAction.action(for: .lfoAssign, .shiftHold) == .openExpression)
        #expect(FunctionAction.action(for: .lfoSelect, .shiftHold) == .clearSelectedLFO)
        for key in [FunctionKeyID.clear, .lfoAssign, .lfoSelect] {
            guard case .hint = FunctionAction.action(for: key, .shiftClick) else {
                Issue.record("a short SHIFT + \(key) must only hint at the 1 s hold"); continue
            }
        }
        #expect(FunctionAction.action(for: .random, .shiftClick) == .randomModulation, "R.MOD is a single press")
        #expect(FunctionAction.action(for: .random, .click) == .randomize)
        #expect(FunctionAction.action(for: .lfoSelect, .click) == .cycleLFO)
        #expect(FunctionAction.action(for: .lfoAssign, .click) == .toggleAssignMode)
    }

    @Test func keyboardShiftNeverCancelsTheVirtualLatch() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.shiftLatched = true
        controller.shiftKeyHeld = true
        controller.shiftKeyHeld = false
        #expect(controller.shiftActive && controller.shiftLatched)
        controller.shiftLatched = false
        controller.shiftKeyHeld = true
        #expect(controller.shiftActive, "momentary keyboard Shift")
        controller.shiftKeyHeld = false
        #expect(!controller.shiftActive)
    }

    // MARK: Destructive-action safeguards

    @Test func clearNeverSendsAnything() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        await drain(controller)
        controller.press(.clear, .click)
        controller.press(.clear, .hold)
        controller.press(.clear, .shiftClick)
        await drain(controller)
        #expect(controller.virtualEvilPet.receivedMessages.isEmpty, "no sample delete exists over MIDI; nothing may be sent")
        #expect(controller.functionStatus?.contains("nothing was sent") == true || controller.functionStatus?.contains("Hold") == true)
    }

    @Test func randomKeepsMixAndVolumeAndCanBeUndone() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        for id in [ParameterID.mix, .volume, .grainsVolume] { #expect(!StudioController.randomizableParameters.contains(id)) }
        controller.setValue(.position, 10)
        controller.press(.random, .click)
        #expect(controller.canUndoFunction)
        controller.undoFunction()
        #expect(controller.value(.position) == 10)
    }

    @Test func initResetsBothLayersWithUndo() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.setValue(.position, 5)
        controller.setValue(.spread, 6)
        controller.perform(.initParameters)
        #expect(controller.value(.position) == ParameterRegistry.definition(.position).defaultValue)
        #expect(controller.value(.spread) == ParameterRegistry.definition(.spread).defaultValue)
        controller.undoFunction()
        #expect(controller.value(.position) == 5 && controller.value(.spread) == 6)
    }

    // MARK: LFO SELECT and assignment

    @Test func lfoSelectDrivesKnobAndModulationTogether() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.press(.lfoSelect, .click)
        #expect(controller.lfoSelection == .lfo2 && controller.selectedSoftwareLFO == 1)
        controller.press(.lfoSelect, .click)
        controller.press(.lfoSelect, .click)
        #expect(controller.lfoSelection == .lfo1 && controller.selectedSoftwareLFO == 0)
    }

    @Test func primaryOrSecondaryTargetFollowsShiftAtDrop() {
        let position = PanelLayout.topRow[0]
        #expect(StudioController.assignmentTarget(position, shift: false) == .position)
        #expect(StudioController.assignmentTarget(position, shift: true) == .spread)
        #expect(StudioController.assignmentTarget(PanelLayout.bottomRow[5], shift: false) == nil, "LFO SPEED is not a destination")
    }

    @Test func releasingShiftNeverChangesAnExistingAssignment() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.shiftKeyHeld = true
        controller.assign(lfo: 0, to: StudioController.assignmentTarget(PanelLayout.topRow[0], shift: controller.shiftActive)!)
        controller.shiftKeyHeld = false
        #expect(controller.softwareLFOs[0].assignments.map(\.destination) == [.spread])
    }

    @Test func clearHoldOnlyDeletesTheSampleOnThePET() {
        guard case .hint = FunctionAction.action(for: .clear, .click) else { Issue.record("short CLEAR must only hint"); return }
        guard case .hardwareOnly(let text) = FunctionAction.action(for: .clear, .hold) else { Issue.record("CLEAR hold"); return }
        #expect(text.contains("deletes the sample"))
    }

    @Test func shiftHoldClearRemovesEveryLFOAssignmentWithUndo() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 0, to: .position)
        controller.assign(lfo: 1, to: .pitch, depthPercent: -40)
        controller.assign(lfo: 2, to: .spread)
        controller.press(.clear, .shiftHold)
        #expect(controller.softwareLFOs.allSatisfy { $0.assignments.isEmpty })
        controller.undoFunction()
        #expect(controller.softwareLFOs.map { $0.assignments.map(\.destination) } == [[.position], [.pitch], [.spread]])
    }

    @Test func secondShiftHoldClearRestoresTheAssignments() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 0, to: .position)
        controller.assign(lfo: 2, to: .spread, depthPercent: -30)
        controller.press(.clear, .shiftHold)
        #expect(controller.softwareLFOs.allSatisfy { $0.assignments.isEmpty })
        controller.press(.clear, .shiftHold)
        #expect(controller.softwareLFOs.map { $0.assignments.map(\.destination) } == [[.position], [], [.spread]])
        #expect(controller.functionStatus?.hasPrefix("REDO") == true)
        controller.press(.clear, .shiftHold)
        #expect(controller.softwareLFOs.allSatisfy { $0.assignments.isEmpty }, "third press clears again")
    }

    @Test func shiftHoldClearNeverRestoresOverNewerWork() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 0, to: .position)
        controller.press(.clear, .shiftHold)
        controller.assign(lfo: 1, to: .pitch)
        controller.press(.clear, .shiftHold)
        #expect(controller.softwareLFOs.allSatisfy { $0.assignments.isEmpty }, "a new assignment makes it a plain clear")

        controller.assign(lfo: 0, to: .position)
        controller.press(.clear, .shiftHold)
        controller.perform(.initParameters)
        controller.press(.clear, .shiftHold)
        #expect(controller.softwareLFOs.allSatisfy { $0.assignments.isEmpty }, "another function in between ends the redo")
    }

    @Test func clearRemovesOnlyTheSelectedLFOAndUndoRestoresIt() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 0, to: .position)
        controller.assign(lfo: 1, to: .pitch, depthPercent: -40)
        controller.lfoSelection = .lfo2
        controller.press(.lfoSelect, .shiftHold)
        #expect(controller.softwareLFOs[1].assignments.isEmpty)
        #expect(controller.softwareLFOs[0].assignments.map(\.destination) == [.position])
        controller.undoFunction()
        #expect(controller.softwareLFOs[1].assignments.map(\.depthPercent) == [-40])
    }

    @Test func randomModulationTouchesOnlyTheSelectedLFO() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 0, to: .position)
        controller.lfoSelection = .lfo3
        controller.press(.random, .shiftClick)
        let rmod = controller.softwareLFOs[2]
        #expect((2...4).contains(rmod.assignments.count) && rmod.enabled)
        #expect(rmod.assignments.allSatisfy { StudioController.modulationDestinations.contains($0.destination) && abs($0.depthPercent) <= 100 })
        #expect(controller.softwareLFOs[0].assignments.map(\.destination) == [.position])
        controller.undoFunction()
        #expect(controller.softwareLFOs[2].assignments.isEmpty)
    }

    @Test func depthIsBipolarAndClamped() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 0, to: .size)
        let id = controller.softwareLFOs[0].assignments[0].id
        controller.setDepth(lfo: 0, assignment: id, depthPercent: -250)
        #expect(controller.softwareLFOs[0].assignments[0].depthPercent == -100)
        controller.removeAssignment(lfo: 0, assignment: id)
        #expect(controller.softwareLFOs[0].assignments.isEmpty)
    }

    @Test func assignmentsPersistAcrossRelaunch() {
        let (controller, store, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.assign(lfo: 1, to: .filterFrequency, depthPercent: 35)
        controller.softwareLFOs[1].waveform = .triangle
        let relaunched = StudioController(store: store)
        #expect(relaunched.softwareLFOs[1].assignments.map(\.destination) == [.filterFrequency])
        #expect(relaunched.softwareLFOs[1].assignments.first?.depthPercent == 35)
        #expect(relaunched.softwareLFOs[1].waveform == .triangle)
    }

    @Test func petLFOSelectionIsSeenOnlyFromItsKnobCC() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(controller.hardwareLFOSeen == nil)
        controller.virtualEvilPet.turnKnob(.lfo2Speed, to: 70)
        await drain(controller)
        #expect(controller.hardwareLFOSeen == .lfo2)
        #expect(controller.lfoSelection == .lfo1, "the editor selection stays independent")
    }
}

/// CC97 → FM frequency, as the firmware computes it.
struct RadioTuningTests {
    @Test func cc97MapsAcrossTheFMBand() {
        #expect(RadioTuning.megahertz(0) == 76 && RadioTuning.megahertz(127) == 108)
        #expect(RadioTuning.label(46) == "87.6" && RadioTuning.label(47) == "87.8")
    }
}
