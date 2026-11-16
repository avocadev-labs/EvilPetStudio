@testable import EvilPetCore
import Foundation
import Testing

/// Guards the PLAY key against the 2026-10-28 regression: the latch mode was not saved, so a
/// rebuild/relaunch silently made PLAY momentary (it stopped on mouse-up), and momentary mode
/// lost its duplicate guard.
@MainActor
struct PlayRegressionTests {
    private func makeController(_ configure: (inout MIDISettings) -> Void = { _ in }) -> (StudioController, PreferenceStore, UserDefaults, String) {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var settings = MIDISettings()
        settings.useVirtualDevice = true
        settings.throttleMilliseconds = 0
        configure(&settings)
        let store = PreferenceStore(defaults: defaults)
        store.save(settings, key: PreferenceStore.settingsKey)
        return (StudioController(store: store), store, defaults, suite)
    }

    private func cc58Values(_ messages: [MIDIMessage]) -> [UInt8] {
        messages.compactMap { if case .controlChange(_, 58, let value) = $0 { return value }; return nil }
    }

    private func count(_ messages: [MIDIMessage], _ wanted: MIDIMessage) -> Int {
        messages.filter { $0 == wanted }.count
    }

    @Test func playLatchSurvivesRelaunch() {
        let (controller, store, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.playLatch = true
        let relaunched = StudioController(store: store)
        #expect(relaunched.playLatch, "a relaunch must keep tap on / tap off")
    }

    @Test func olderStoredSettingsDecodeWithMomentaryPlay() throws {
        let json = #"{"channel":1,"outputName":"DOREMiDi","playVelocity":100}"#
        let settings = try JSONDecoder().decode(MIDISettings.self, from: Data(json.utf8))
        #expect(!settings.playLatch && settings.channel == 1 && settings.outputName == "DOREMiDi")
    }

    @Test func latchedClickStartsThenStopsAndStaysStopped() {
        let (controller, _, defaults, suite) = makeController { $0.playLatch = true }
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.play(pressed: true)   // click 1: PLAY
        controller.play(pressed: false)  // mouse-up must not stop a latched PLAY
        controller.engine.waitUntilIdle()
        #expect(cc58Values(controller.virtualEvilPet.receivedMessages) == [127])
        controller.play(pressed: true)   // click 2: STOP
        controller.play(pressed: false)
        controller.engine.waitUntilIdle()
        let received = controller.virtualEvilPet.receivedMessages
        #expect(cc58Values(received) == [127, 0])
        #expect(count(received, .continueClock) == 0, "Continue is undocumented and never sent")
        #expect(count(received, .stop) == 0, "the CC58 method never adds a realtime Stop")
        #expect(!controller.playHeld)
    }

    @Test func momentaryRepeatedPressAndReleaseSendOnePlayAndOneStop() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.play(pressed: true)
        controller.play(pressed: true)
        controller.play(pressed: false)
        controller.play(pressed: false)
        controller.engine.waitUntilIdle()
        let received = controller.virtualEvilPet.receivedMessages
        #expect(received == [
            .controlChange(channel: 0, controller: 58, value: 127),
            .noteOn(channel: 0, note: 60, velocity: 100),
            .noteOff(channel: 0, note: 60, velocity: 0),
            .controlChange(channel: 0, controller: 58, value: 0),
        ])
    }

    @Test func deviceReportedStopLetsLatchedClickPlayAgain() {
        // The button-state tracker may follow the device, but it must never turn a PLAY click
        // into a STOP when the device last said it stopped.
        let (controller, _, defaults, suite) = makeController { $0.playLatch = true }
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.keyStates.report(.playEnable, false)
        controller.play(pressed: true)
        controller.engine.waitUntilIdle()
        #expect(cc58Values(controller.virtualEvilPet.receivedMessages) == [127])
    }

    @Test func spaceTogglesPlayInMomentaryMode() {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.togglePlay()  // SPACE 1: PLAY, held without a key-up
        controller.engine.waitUntilIdle()
        #expect(cc58Values(controller.virtualEvilPet.receivedMessages) == [127])
        #expect(controller.playHeld)
        controller.togglePlay()  // SPACE 2: STOP
        controller.engine.waitUntilIdle()
        #expect(cc58Values(controller.virtualEvilPet.receivedMessages) == [127, 0])
        #expect(!controller.playHeld)
    }
}
