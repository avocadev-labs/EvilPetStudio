@testable import EvilPetCore
import Foundation
import Testing

/// fw 1.72 PLAY by MIDI Start / Stop: one method per action, no Continue, and a sent Start is
/// never treated as the PET's confirmation.
@MainActor
struct PlaybackMethodTests {
    private func makeController(_ configure: (inout MIDISettings) -> Void = { _ in }) -> (StudioController, UserDefaults, String) {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var settings = MIDISettings()
        settings.useVirtualDevice = true
        settings.throttleMilliseconds = 0
        configure(&settings)
        let store = PreferenceStore(defaults: defaults)
        store.save(settings, key: PreferenceStore.settingsKey)
        return (StudioController(store: store), defaults, suite)
    }

    private func transportController() -> (StudioController, UserDefaults, String) {
        makeController { $0.playbackMethod = .midiTransport; $0.playLatch = true }
    }

    /// Lets queued MIDI and the main-queue inbound handler run.
    private func drain(_ controller: StudioController) async {
        controller.engine.waitUntilIdle()
        try? await Task.sleep(nanoseconds: 30_000_000)
    }

    @Test func transportMessagesAreStartAndStopOnly() {
        let method = PlaybackMethod.midiTransport
        let play = method.messages(on: true, channel: 3, velocity: 100, releaseHeldNote: true)
        let stop = method.messages(on: false, channel: 3, velocity: 100, releaseHeldNote: true)
        #expect(play == [.start] && stop == [.stop])
        #expect(MIDIMessage.start.bytes == [0xFA] && MIDIMessage.stop.bytes == [0xFC])
    }

    @Test func ccMethodNeverSendsRealtime() {
        let method = PlaybackMethod.playEnableCC
        let all = method.messages(on: true, channel: 0, velocity: 90, releaseHeldNote: true)
            + method.messages(on: false, channel: 0, velocity: 90, releaseHeldNote: false)
        #expect(all == [.noteOff(channel: 0, note: 60, velocity: 0), .controlChange(channel: 0, controller: 58, value: 127),
                        .noteOn(channel: 0, note: 60, velocity: 90),
                        .noteOff(channel: 0, note: 60, velocity: 0), .controlChange(channel: 0, controller: 58, value: 0)])
        #expect(!all.contains { $0.isRealtime })
    }

    @Test func latchedTransportClicksSendOneStartThenOneStop() async {
        let (controller, defaults, suite) = transportController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.play(pressed: true)
        controller.play(pressed: false)
        controller.play(pressed: true)
        controller.play(pressed: false)
        await drain(controller)
        #expect(controller.virtualEvilPet.receivedMessages == [.start, .stop],
                "no CC58, no note 60, no Continue alongside Start/Stop")
    }

    @Test func momentaryTransportPressAndReleaseSendStartAndStop() async {
        let (controller, defaults, suite) = makeController { $0.playbackMethod = .midiTransport }
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.play(pressed: true)
        controller.play(pressed: true)
        controller.play(pressed: false)
        controller.play(pressed: false)
        await drain(controller)
        #expect(controller.virtualEvilPet.receivedMessages == [.start, .stop])
    }

    @Test func sentStartAndItsThruEchoStayUnconfirmed() async {
        let (controller, defaults, suite) = transportController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.play(pressed: true)
        await drain(controller)  // the virtual PET's THRU echoes the Start back
        let reading = controller.keyState(.play)
        #expect(reading.indicator == .unconfirmed(true))
        #expect(reading.basis == .sent && reading.reported == nil)
        #expect(controller.functionStatus?.contains("Not confirmed") == true)
    }

    @Test func thePETsOwnCC58ConfirmsTransportPlay() async {
        let (controller, defaults, suite) = transportController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.play(pressed: true)
        await drain(controller)
        controller.virtualEvilPet.turnKnob(.playEnable, to: 127)  // the PET transmits PLAY itself
        await drain(controller)
        #expect(controller.keyState(.play).indicator == .confirmedOn)
    }

    @Test func noOutputSendsNothingAndClaimsNothing() async {
        let (controller, defaults, suite) = transportController()
        defer { defaults.removePersistentDomain(forName: suite) }
        try? controller.virtualEvilPet.selectOutput(nil)
        controller.play(pressed: true)
        await drain(controller)
        #expect(controller.virtualEvilPet.receivedMessages.isEmpty)
        #expect(controller.keyState(.play).indicator == .unknown)
        #expect(controller.functionStatus?.contains("not sent") == true)
    }

    @Test func resyncForgetsTransportPlayAndSendsNothing() async {
        let (controller, defaults, suite) = transportController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.play(pressed: true)
        await drain(controller)
        let before = controller.virtualEvilPet.receivedMessages.count
        controller.resyncKeyStates()
        await drain(controller)
        #expect(controller.keyState(.play).indicator == .unknown)
        #expect(controller.virtualEvilPet.receivedMessages.count == before)
    }

    @Test func panicStopsWithTheSelectedMethod() async {
        let (controller, defaults, suite) = transportController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.panic()
        await drain(controller)
        let received = controller.virtualEvilPet.receivedMessages
        #expect(received.first == .stop)
        #expect(received.contains(.noteOff(channel: 0, note: 60, velocity: 0)))
        #expect(!received.contains { if case .controlChange(_, 58, _) = $0 { return true }; return false })
    }

    @Test func storedSettingsDecodeToTheCCMethodUnlessTransportWasChosen() throws {
        let old = #"{"channel":1,"playVelocity":100}"#
        let future = #"{"channel":1,"playbackMethod":"somethingNewer"}"#
        #expect(try JSONDecoder().decode(MIDISettings.self, from: Data(old.utf8)).playbackMethod == .playEnableCC)
        #expect(try JSONDecoder().decode(MIDISettings.self, from: Data(future.utf8)).playbackMethod == .playEnableCC)
        var settings = MIDISettings()
        settings.playbackMethod = .midiTransport
        let roundTrip = try JSONDecoder().decode(MIDISettings.self, from: JSONEncoder().encode(settings))
        #expect(roundTrip.playbackMethod == .midiTransport)
    }

    @Test func lineInputChannelAndRxTransportHaveNoMIDIControl() {
        for id in ["lineChannel", "rxTransport"] {
            let setting = DeviceSettings.all.first { $0.id == id }
            #expect(setting != nil && setting?.isRemote == false)
        }
    }
}
