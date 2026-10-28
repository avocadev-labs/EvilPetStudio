@testable import EvilPetCore
import Foundation
import Testing

/// Requested vs reported key state: a send is never treated as proof of the device's state.
struct KeyStateTrackerTests {
    @Test func unknownUntilSentOrReported() {
        let tracker = KeyStateTracker()
        let reading = tracker.reading(.recordEnable)
        #expect(reading == .unknown)
        #expect(reading.toggledTarget, "unknown → a click sends ON")
    }

    @Test func requestIsInferredNotConfirmed() {
        var tracker = KeyStateTracker()
        tracker.request(.bypassEnable, true)
        let reading = tracker.reading(.bypassEnable)
        #expect(reading.isOn == true)
        #expect(reading.confidence == .inferred)
        #expect(reading.reported == nil)
    }

    @Test func laterReportOverridesRequestAndConfirms() {
        var tracker = KeyStateTracker()
        tracker.request(.playEnable, true)
        tracker.report(.playEnable, false)
        let reading = tracker.reading(.playEnable)
        #expect(reading.isOn == false)
        #expect(reading.confidence == .confirmed)
        #expect(reading.requested == true)
        #expect(reading.toggledTarget, "device says OFF → next click sends ON, not a blind inversion")
    }

    @Test func laterRequestIsInferredButKeepsLastReport() {
        var tracker = KeyStateTracker()
        tracker.report(.recordEnable, true)
        tracker.request(.recordEnable, false)
        let reading = tracker.reading(.recordEnable)
        #expect(reading.isOn == false)
        #expect(reading.confidence == .inferred)
        #expect(reading.reported == true)
    }

    @Test func resetForgetsEverything() {
        var tracker = KeyStateTracker()
        tracker.report(.recordEnable, true)
        tracker.reset()
        #expect(tracker.reading(.recordEnable) == .unknown)
    }

    @Test func keyBehaviorAudit() {
        #expect(PanelKey.allCases.filter { $0.behavior == .levelCC } == [.play, .record, .bypass])
        #expect(PanelKey.shift.behavior == .editorLatch)
        #expect(PanelKey.shift.parameter == nil, "SHIFT has no MIDI command")
        #expect(PanelKey.key(for: .bypassEnable) == .bypass)
        #expect(PanelKey.key(for: .position) == nil)
    }
}

/// The controller derives every key click from the best-known state, including device reports.
@MainActor
struct ControllerKeyStateTests {
    private func makeController() -> (StudioController, UserDefaults, String) {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var settings = MIDISettings()
        settings.useVirtualDevice = true
        settings.throttleMilliseconds = 0
        PreferenceStore(defaults: defaults).save(settings, key: PreferenceStore.settingsKey)
        return (StudioController(store: PreferenceStore(defaults: defaults)), defaults, suite)
    }

    @Test func recordClickFollowsHardwareReport() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.keyStates.report(.recordEnable, true)  // e.g. RECORD pressed on the device
        controller.toggleRecord()
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages == [.controlChange(channel: 0, controller: 69, value: 0)])
        #expect(controller.keyState(.record).confidence == .inferred)
    }

    @Test func bypassAlternatesAbsoluteValues() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.toggleBypass()
        controller.toggleBypass()
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages == [
            .controlChange(channel: 0, controller: 59, value: 127),
            .controlChange(channel: 0, controller: 59, value: 0),
        ])
    }

    @Test func latchedPlayRestartsAfterDeviceStoppedWithoutStackingNote() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.engine.waitUntilIdle()
        controller.playLatch = true
        controller.play(pressed: true)
        controller.keyStates.report(.playEnable, false)  // device stopped on its own
        controller.play(pressed: true)
        controller.engine.waitUntilIdle()
        let received = controller.virtualEvilPet.receivedMessages
        let cc58 = received.filter { if case .controlChange(_, 58, _) = $0 { return true }; return false }
        #expect(cc58 == [.controlChange(channel: 0, controller: 58, value: 127),
                         .controlChange(channel: 0, controller: 58, value: 127)])
        #expect(received.contains(.noteOff(channel: 0, note: 60, velocity: 0)), "held note released before re-trigger")
    }

    @Test func effectiveShiftIsKeyHeldOrLatched() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(!controller.shiftActive)
        controller.shiftKeyHeld = true
        #expect(controller.shiftActive)
        controller.shiftKeyHeld = false
        controller.shiftLatched = true
        #expect(controller.shiftActive)
    }

    @Test func shiftLayerModulationDestinations() {
        let primary = StudioController.modulationDestinations(shiftLayer: false)
        let secondary = StudioController.modulationDestinations(shiftLayer: true)
        #expect(!secondary.isEmpty)
        #expect(Set(primary).isDisjoint(with: secondary))
        let next = StudioController.nextModulationDestination(used: [], shiftLayer: true)
        #expect(next == secondary.first)
    }
}
