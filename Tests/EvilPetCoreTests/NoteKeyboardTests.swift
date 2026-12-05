import Foundation
import Testing
@testable import EvilPetCore

/// The on-screen keyboard sends plain note on / off and never disturbs PLAY's note 60.
@MainActor
struct NoteKeyboardTests {
    private func makeController(virtual: Bool = true) -> (StudioController, UserDefaults, String) {
        let suite = "evilpet.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var settings = MIDISettings()
        settings.useVirtualDevice = virtual
        settings.throttleMilliseconds = 0
        PreferenceStore(defaults: defaults).save(settings, key: PreferenceStore.settingsKey)
        return (StudioController(store: PreferenceStore(defaults: defaults)), defaults, suite)
    }

    @Test func pressAndReleaseSendOneNoteOnAndOneNoteOff() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.noteOn(64)
        controller.noteOn(64)  // a drag keeps reporting the press
        #expect(controller.heldNotes == [64])
        controller.noteOff(64)
        controller.noteOff(64)
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages == [
            .noteOn(channel: 0, note: 64, velocity: 100),
            .noteOff(channel: 0, note: 64, velocity: 0),
        ])
        #expect(controller.heldNotes.isEmpty)
    }

    @Test func releaseAllNotesReleasesEveryHeldNote() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.noteOn(67)
        controller.noteOn(48)
        controller.releaseAllNotes()
        controller.engine.waitUntilIdle()
        #expect(controller.virtualEvilPet.receivedMessages.suffix(2) == [
            .noteOff(channel: 0, note: 48, velocity: 0),
            .noteOff(channel: 0, note: 67, velocity: 0),
        ])
        #expect(controller.heldNotes.isEmpty)
    }

    @Test func keyboardNeverReleasesTheNoteHeldByPlay() {
        let (controller, defaults, suite) = makeController()
        defer { defaults.removePersistentDomain(forName: suite) }
        controller.send(.play, on: true)
        controller.noteOn(60)
        controller.noteOff(60)
        controller.engine.waitUntilIdle()
        let noteOffs = controller.virtualEvilPet.receivedMessages.filter {
            if case .noteOff = $0 { return true } else { return false }
        }
        #expect(noteOffs.isEmpty)
        #expect(controller.playHeld)
    }

    @Test func nothingIsHeldWithoutAnOutput() {
        let (controller, defaults, suite) = makeController(virtual: false)
        defer { defaults.removePersistentDomain(forName: suite) }
        guard !controller.canReachOutput else { return }  // a real adapter was auto-selected
        controller.noteOn(60)
        #expect(controller.heldNotes.isEmpty)
    }

    @Test func layoutCoversTwoOctavesAroundC3() {
        #expect(NoteKeyboardLayout.whiteNotes.count == 15)
        #expect(NoteKeyboardLayout.blackKeys.count == 10)
        #expect(NoteKeyboardLayout.blackKeys.first == .init(note: 49, leftWhiteIndex: 0))
        #expect(NoteKeyboardLayout.name(60) == "C3")
        #expect(NoteKeyboardLayout.name(61) == "C#3")
    }
}
