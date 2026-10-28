import Foundation
import Testing
@testable import EvilPetCore

struct PlayTriggerTests {
    @Test func learnsNoteAndReportsPlaybackFromVelocity() {
        let trigger = PlayTrigger.learn(from: .noteOn(channel: 0, note: 60, velocity: 100))
        #expect(trigger == PlayTrigger(kind: .note, number: 60, channel: 0))
        #expect(trigger?.playbackState(for: .noteOn(channel: 0, note: 60, velocity: 100), anyChannel: false) == true)
        #expect(trigger?.playbackState(for: .noteOff(channel: 0, note: 60, velocity: 0), anyChannel: false) == false)
        #expect(trigger?.playbackState(for: .noteOn(channel: 0, note: 60, velocity: 0), anyChannel: false) == false)
    }

    @Test func learnsControlChangeWithThreshold() {
        let trigger = PlayTrigger.learn(from: .controlChange(channel: 0, controller: 69, value: 127))
        #expect(trigger?.kind == .controlChange)
        #expect(trigger?.playbackState(for: .controlChange(channel: 0, controller: 69, value: 127), anyChannel: false) == true)
        #expect(trigger?.playbackState(for: .controlChange(channel: 0, controller: 69, value: 0), anyChannel: false) == false)
    }

    @Test func doesNotMatchUnrelatedMessages() {
        let trigger = PlayTrigger(kind: .note, number: 60, channel: 0)
        // A knob CC must never be read as playback.
        #expect(trigger.playbackState(for: .controlChange(channel: 0, controller: 49, value: 127), anyChannel: false) == nil)
        // Wrong channel is rejected unless anyChannel.
        #expect(trigger.matches(.noteOn(channel: 3, note: 60, velocity: 100), anyChannel: false) == false)
        #expect(trigger.matches(.noteOn(channel: 3, note: 60, velocity: 100), anyChannel: true) == true)
    }

    @Test func realtimeCannotBeLearned() {
        #expect(PlayTrigger.learn(from: .controlChange(channel: 0, controller: 1, value: 1)) != nil)
        #expect(PlayTrigger.learn(from: .pitchBend(channel: 0, value: 8192)) == nil)
    }

    @Test func settingsDecodeToleratesMissingNewKeys() throws {
        // Older stored JSON without learnedPlay / preventSleepWhilePlaying must not wipe fields.
        let json = #"{"channel":7,"receiveAnyChannel":true}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(MIDISettings.self, from: json)
        #expect(decoded.channel == 7)
        #expect(decoded.receiveAnyChannel == true)
        #expect(decoded.learnedPlay == nil)
        #expect(decoded.preventSleepWhilePlaying == false)
        #expect(decoded.playVelocity == 100)
    }
}
