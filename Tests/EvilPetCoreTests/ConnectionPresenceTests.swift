@testable import EvilPetCore
import Foundation
import Testing

/// Adapter vs device presence: only received MIDI proves the PET; silence is never "disconnected".
@MainActor
struct ConnectionPresenceTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func adapterGoneIsDisconnected() {
        let presence = ConnectionPresence.evaluate(adapterConnected: false, adapterSince: nil, lastHeard: t0, now: t0)
        #expect(presence.state == .disconnected && presence.lastHeard == t0, "the last-heard time is kept")
    }

    @Test func adapterWithoutMessagesIsNotVerified() {
        let presence = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0, lastHeard: nil, now: t0 + 600)
        #expect(presence.state == .notVerified && presence.adapterConnected)
    }

    @Test func recentMessageMeansActiveAndSilenceOnlyMeansNotVerified() {
        let active = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0, lastHeard: t0 + 10, now: t0 + 20)
        #expect(active.state == .active)
        let quiet = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0, lastHeard: t0 + 10, now: t0 + 600)
        #expect(quiet.state == .notVerified, "an idle PET is not reported as disconnected")
    }

    @Test func messagesFromBeforeAReconnectDoNotCount() {
        let presence = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0 + 50, lastHeard: t0 + 40, now: t0 + 55)
        #expect(presence.state == .notVerified)
    }

    @Test func hardwareStatusFollowsAdapterAndFirstMessageNotSilence() {
        let gone = ConnectionPresence.evaluate(adapterConnected: false, adapterSince: nil, lastHeard: t0, now: t0)
        #expect(gone.hardwareStatus == .disconnected)
        let unheard = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0, lastHeard: nil, now: t0 + 600)
        #expect(unheard.hardwareStatus == .unverified)
        let idle = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0, lastHeard: t0 + 10, now: t0 + 3_600)
        #expect(idle.hardwareStatus == .connected, "an idle PET stays connected; silence proves nothing")
        let staleFromBeforeReconnect = ConnectionPresence.evaluate(adapterConnected: true, adapterSince: t0 + 50, lastHeard: t0 + 40, now: t0 + 55)
        #expect(staleFromBeforeReconnect.hardwareStatus == .unverified, "a replug needs fresh proof")
    }

    @Test func controllerHearsTheVirtualDevice() async {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var settings = MIDISettings()
        settings.useVirtualDevice = true
        let store = PreferenceStore(defaults: defaults)
        store.save(settings, key: PreferenceStore.settingsKey)
        let controller = StudioController(store: store)
        #expect(controller.presence.state == .notVerified, "adapter present, PET not heard yet")
        #expect(controller.presence.hardwareStatus == .unverified)
        let before = controller.virtualEvilPet.receivedMessages.count
        controller.virtualEvilPet.turnKnob(.position, to: 30)
        controller.engine.waitUntilIdle()
        try? await Task.sleep(nanoseconds: 30_000_000)
        #expect(controller.presence.state == .active && controller.presence.lastHeard != nil)
        #expect(controller.presence.hardwareStatus == .connected)
        #expect(controller.virtualEvilPet.receivedMessages.count == before, "presence detection never sends anything")
    }
}
