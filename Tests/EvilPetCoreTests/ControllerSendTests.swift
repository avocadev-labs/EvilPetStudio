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

    @Test func playKeySendsNote60OnAndOff() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.play(pressed: true)
        controller.play(pressed: false)
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages == [
            .noteOn(channel: 0, note: 60, velocity: 100),
            .noteOff(channel: 0, note: 60, velocity: 0),
        ])
    }

    @Test func diagnosticsValueParsing() {
        #expect(DiagnosticsSession.parseValues("20 64 110") == [20, 64, 110])
        #expect(DiagnosticsSession.parseValues("20,200, x 5") == [20, 5])
    }
}
