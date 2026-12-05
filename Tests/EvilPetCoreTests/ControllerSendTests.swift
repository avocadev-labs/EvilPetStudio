@testable import EvilPetCore
import Foundation
import Testing

/// The UI path (StudioController) must put real MIDI on the wire, not only update state.
@MainActor
struct ControllerSendTests {
    private func makeController(channel: Int = 1) -> (StudioController, UserDefaults, String) {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var settings = MIDISettings()
        settings.useVirtualDevice = true
        settings.channel = channel
        settings.throttleMilliseconds = 0
        PreferenceStore(defaults: defaults).save(settings, key: PreferenceStore.settingsKey)
        return (StudioController(store: PreferenceStore(defaults: defaults)), defaults, suite)
    }

    @Test func knobMoveTransmitsControlChange() {
        let (controller, defaults, suite) = makeController(channel: 3)
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.setValue(.position, 20)
        controller.setValue(.filterFrequency, 110)
        controller.engine.waitUntilIdle()
        let received = controller.virtualEvilPet.receivedMessages
        #expect(received.contains(.controlChange(channel: 2, controller: 49, value: 20)))
        #expect(received.contains(.controlChange(channel: 2, controller: 70, value: 110)))
        #expect(MIDIMessage.controlChange(channel: 2, controller: 49, value: 20).bytes == [0xB2, 0x31, 0x14])
    }

    @Test func playSendsContinueCC58AndNoteInOrderThenStop() {
        // PLAY: Continue (transport) → CC58 (verified trigger) → note 60 (preserved).
        // STOP: note 60 off → CC58=0 → Stop. CC58 sends without the reserved-CC opt-in.
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.play(pressed: true)
        controller.play(pressed: false)
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages == [
            .continueClock,
            .controlChange(channel: 0, controller: 58, value: 127),
            .noteOn(channel: 0, note: 60, velocity: 100),
            .noteOff(channel: 0, note: 60, velocity: 0),
            .controlChange(channel: 0, controller: 58, value: 0),
            .stop,
        ])
    }

    @Test func bypassSendsCC59WithoutOptIn() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.toggleBypass()
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages == [
            .controlChange(channel: 0, controller: 59, value: 127),
        ])
    }

    @Test func shiftLayerAndLFOSelectionSendTheirOwnCCs() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        let position = PanelLayout.topRow[0]
        let lfoKnob = PanelLayout.bottomRow[5]
        controller.shiftLatched = true
        controller.setValue(position.parameter(shift: controller.shiftActive, lfo: controller.lfoSelection), 90)
        controller.shiftLatched = false
        controller.cycleLFO()
        controller.setValue(lfoKnob.parameter(shift: false, lfo: controller.lfoSelection), 30)
        controller.cycleLFO()
        controller.setValue(lfoKnob.parameter(shift: true, lfo: controller.lfoSelection), 100)
        controller.engine.waitUntilIdle()
        let received = controller.virtualEvilPet.receivedMessages
        #expect(received.contains(.controlChange(channel: 0, controller: 42, value: 90)), "SHIFT POSITION = spread CC42")
        #expect(received.contains(.controlChange(channel: 0, controller: 77, value: 30)), "LFO 2 speed CC77")
        #expect(received.contains(.controlChange(channel: 0, controller: 83, value: 100)), "LFO 3 type CC83")
    }

    @Test func diagnosticsValueParsing() {
        #expect(DiagnosticsSession.parseValues("20 64 110") == [20, 64, 110])
        #expect(DiagnosticsSession.parseValues("20,200, x 5") == [20, 5])
    }
}
