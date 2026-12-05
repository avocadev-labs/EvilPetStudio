@testable import EvilPetCore
import Foundation
import Testing

/// The unified PLAY / RECORD / BYPASS state manager: requested, reported and aligned states stay
/// apart, only the device can CONFIRM, and nothing claims a state the hardware never reported.
@MainActor
struct KeyStateManagerTests {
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

    /// Lets queued MIDI and the main-queue inbound handler run (it needs this test to suspend).
    private func drain(_ controller: StudioController) async {
        controller.engine.waitUntilIdle()
        try? await Task.sleep(nanoseconds: 30_000_000)
    }

    private func sent(_ controller: StudioController, cc: UInt8) -> [UInt8] {
        controller.virtualEvilPet.receivedMessages.compactMap {
            if case .controlChange(_, cc, let value) = $0 { return value }; return nil
        }
    }

    @Test func unknownInitialStateShowsUnknownAndFirstClickSendsOn() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        for key in [PanelKey.play, .record, .bypass] { #expect(controller.keyState(key).indicator == .unknown) }
        controller.toggleBypass()
        await drain(controller)
        #expect(sent(controller, cc: 59) == [127])
    }

    @Test func missingFeedbackStaysAmberNeverConfirmed() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.virtualEvilPet.thruEnabled = false  // no echo, no report
        controller.toggleRecord()
        await drain(controller)
        let reading = controller.keyState(.record)
        #expect(reading.indicator == .unconfirmed(true) && reading.confidence == .inferred && reading.basis == .sent)
    }

    @Test func thruEchoIsNotAConfirmation() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.toggleBypass()  // THRU on: the same CC59 comes straight back
        await drain(controller)
        #expect(controller.keyState(.bypass).indicator == .unconfirmed(true))
    }

    @Test func hardwarePressOutsideTheAppIsConfirmedAndDrivesTheNextClick() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.toggleBypass()                               // app: ON (unconfirmed)
        await drain(controller)
        controller.virtualEvilPet.turnKnob(.bypassEnable, to: 0) // physical BYPASS: device reports OFF
        await drain(controller)
        #expect(controller.keyState(.bypass).indicator == .confirmedOff)
        controller.toggleBypass()                               // must send ON, not a blind OFF
        await drain(controller)
        #expect(sent(controller, cc: 59) == [127, 127])
    }

    @Test func hardwarePlayReportDrivesMenuBarPlayback() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(!controller.playbackActive)
        controller.virtualEvilPet.turnKnob(.playEnable, to: 127)
        await drain(controller)
        #expect(controller.keyState(.play).indicator == .confirmedOn && controller.playbackActive)
        controller.play(pressed: true)  // app-sent STOP is only inferred
        controller.play(pressed: false)
        await drain(controller)
        #expect(!controller.playbackActive, "the menu bar shows Playing only while the device confirms it")
    }

    @Test func repeatedClicksAlternateAbsoluteValues() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        for _ in 0..<4 { controller.toggleRecord() }
        await drain(controller)
        #expect(sent(controller, cc: 69) == [127, 0, 127, 0])
    }

    @Test func resyncSendsNothingAndForgetsAssumptions() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.toggleRecord()
        controller.toggleBypass()
        await drain(controller)
        let before = controller.virtualEvilPet.receivedMessages.count
        controller.resyncKeyStates()
        await drain(controller)
        #expect(controller.virtualEvilPet.receivedMessages.count == before, "Resync never sends RECORD / PLAY / CLEAR")
        for key in [PanelKey.play, .record, .bypass] { #expect(controller.keyState(key).indicator == .unknown) }
        controller.toggleRecord()  // after Resync a click is never skipped as "unchanged"
        await drain(controller)
        #expect(sent(controller, cc: 69) == [127, 127])
    }

    @Test func manualAlignmentSendsNothingAndIsNotConfirmed() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.align(.record, on: true)
        await drain(controller)
        #expect(controller.virtualEvilPet.receivedMessages.isEmpty)
        let reading = controller.keyState(.record)
        #expect(reading.indicator == .unconfirmed(true) && reading.basis == .aligned)
        controller.toggleRecord()
        await drain(controller)
        #expect(sent(controller, cc: 69) == [0], "the click follows the aligned state")
    }

    @Test func reconnectForgetsTheHardwareState() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.virtualEvilPet.turnKnob(.bypassEnable, to: 127)
        await drain(controller)
        #expect(controller.keyState(.bypass).indicator == .confirmedOn)
        controller.selectOutput(nil)
        controller.selectOutput(controller.destinations.first)
        await drain(controller)
        #expect(controller.keyState(.bypass).indicator == .unknown)
    }

    @Test func restartNeverRestoresAKnownHardwareState() async {
        let (controller, store, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.toggleRecord()
        controller.virtualEvilPet.turnKnob(.bypassEnable, to: 127)
        await drain(controller)
        store.save([ParameterID.recordEnable: 127, .bypassEnable: 127, .playEnable: 127, .position: 33],
                   key: PreferenceStore.lastStateKey)
        let relaunched = StudioController(store: store)
        for key in [PanelKey.play, .record, .bypass] { #expect(relaunched.keyState(key).indicator == .unknown) }
        #expect(relaunched.value(.position) == 33, "ordinary knob values are still restored")
        #expect(relaunched.state.origin(.recordEnable) == .unknown)
    }

    @Test func lfosRandomAndInitNeverTouchHardwareStateKeys() async {
        let keys: Set<ParameterID> = [.playEnable, .recordEnable, .bypassEnable]
        #expect(keys.isDisjoint(with: StudioController.modulationDestinations))
        #expect(keys.isDisjoint(with: StudioController.randomizableParameters))
        #expect(keys.isDisjoint(with: StudioController.soundParameters))
    }

    @Test func controlSurfaceAndSettingsUseTheSameKeyPath() async {
        let (controller, _, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.setValue(.playEnable, 127)  // Control Surface switch
        await drain(controller)
        let received = controller.virtualEvilPet.receivedMessages
        #expect(received.contains(.controlChange(channel: 0, controller: 58, value: 127))
                    && received.contains(.noteOn(channel: 0, note: 60, velocity: 100)),
                "a PLAY from anywhere sends the full, working PLAY sequence")
        #expect(controller.keyState(.play).indicator == .unconfirmed(true))
    }

    @Test func editorOnlyKeysHaveNoHardwareState() async {
        for key in PanelKey.allCases where key.behavior != .levelCC {
            #expect(key.parameter == nil && !key.deviceTransmitsState)
        }
        #expect(PanelKey.shift.behavior == .editorLatch)
    }
}
