@testable import EvilPetCore
import Foundation
import Testing

struct InboundRouterTests {
    @Test func routesMappedCCOnMatchingChannel() {
        let message = MIDIMessage.controlChange(channel: 2, controller: 49, value: 99)
        #expect(InboundRouter.route(message, channel: 2, anyChannel: false) == .parameter(.position, 99))
        #expect(InboundRouter.route(message, channel: 0, anyChannel: false) == .wrongChannel)
        #expect(InboundRouter.route(message, channel: 0, anyChannel: true) == .parameter(.position, 99))
    }

    @Test func classifiesOtherMessages() {
        #expect(InboundRouter.route(.controlChange(channel: 0, controller: 48, value: 1), channel: 0, anyChannel: false) == .unmappedCC(48))
        #expect(InboundRouter.route(.controlChange(channel: 0, controller: 123, value: 0), channel: 0, anyChannel: false) == .channelMode(123))
        #expect(InboundRouter.route(.noteOn(channel: 0, note: 60, velocity: 1), channel: 0, anyChannel: false) == .monitorOnly)
    }
}

struct HardwareStateTests {
    @Test func startsUnknownAtNeutralDefaults() {
        let state = HardwareState()
        #expect(state.origin(.position) == .unknown)
        #expect(state.value(.pitch) == 64)
        #expect(state.value(.volume) == 100)
    }

    @Test func tracksOrigin() {
        var state = HardwareState()
        state.applyLocal(.position, 10)
        #expect(state.origin(.position) == .app)
        let result1 = state.applyRemote(.position, 20)
        #expect(result1)
        #expect(state.value(.position) == 20 && state.origin(.position) == .hardware)
        let result2 = state.applyRemote(.position, 20)
        #expect(!result2)
        state.invalidateOrigins()
        #expect(state.origin(.position) == .unknown && state.value(.position) == 20)
    }

    @Test func assumedValuesAreNotClaimedAsSent() {
        var state = HardwareState()
        state.assume([.size: 200])
        #expect(state.value(.size) == 127)
        #expect(state.origin(.size) == .unknown)
    }
}

struct MIDISettingsTests {
    @Test func validationClampsEveryField() {
        var settings = MIDISettings()
        settings.channel = 40
        settings.throttleMilliseconds = .infinity
        settings.echoWindowMilliseconds = -3
        settings.playVelocity = 0
        let valid = settings.validated()
        #expect(valid.channel == 16)
        #expect(valid.throttleMilliseconds == 10)
        #expect(valid.echoWindowMilliseconds == MIDISettings.echoWindowRange.lowerBound)
        #expect(valid.playVelocity == 1)
        #expect(valid.wireChannel == 15)
    }

    @Test func roundTripsThroughPreferences() throws {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PreferenceStore(defaults: defaults)
        var settings = MIDISettings()
        settings.channel = 7
        settings.outputName = "USB MIDI Device"
        store.save(settings, key: PreferenceStore.settingsKey)
        #expect(store.load(MIDISettings.self, key: PreferenceStore.settingsKey) == settings)
    }
}

struct EndpointMatcherTests {
    private let usbOut = MIDIEndpointInfo(uniqueID: 1, name: "USB MIDI Device", deviceName: "USB MIDI Device", manufacturer: "Generic")
    private let usbIn = MIDIEndpointInfo(uniqueID: 2, name: "USB MIDI Device", deviceName: "USB MIDI Device", manufacturer: "Generic")
    private let iac = MIDIEndpointInfo(uniqueID: 3, name: "IAC Driver Bus 1", deviceName: "IAC Driver", manufacturer: "Apple Inc.")
    private let maxPort = MIDIEndpointInfo(uniqueID: 4, name: "from Max 1")
    private let doremidi = MIDIEndpointInfo(uniqueID: 5, name: "DOREMiDi", deviceName: "DOREMiDi", manufacturer: "DOREMiDi")
    private let keyboard = MIDIEndpointInfo(uniqueID: 6, name: "KeyStep mk2", deviceName: "KeyStep mk2", manufacturer: "Arturia")

    @Test func recognisesAdaptersAndSoftwarePorts() {
        #expect(usbOut.isLikelyMIDIAdapter)
        #expect(doremidi.isLikelyMIDIAdapter)
        #expect(!keyboard.isLikelyMIDIAdapter)
        #expect(iac.isSoftwarePort && maxPort.isSoftwarePort)
        #expect(!usbOut.isSoftwarePort)
    }

    @Test func picksTheSoleAdapterPair() {
        let pair = EndpointMatcher.soleAdapter(sources: [usbIn, maxPort], destinations: [usbOut, iac, keyboard])
        #expect(pair?.destination == usbOut)
        #expect(pair?.source == usbIn)
    }

    @Test func ambiguousWhenTwoAdaptersAreOnline() {
        #expect(EndpointMatcher.soleAdapter(sources: [], destinations: [usbOut, doremidi]) == nil)
    }

    @Test func pairsDestinationWithSourceOfSameDevice() {
        #expect(EndpointMatcher.destination(pairedWith: usbIn, in: [doremidi, usbOut]) == usbOut)
    }
}
