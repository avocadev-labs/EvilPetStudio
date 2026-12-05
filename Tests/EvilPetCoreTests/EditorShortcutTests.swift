@testable import EvilPetCore
import Testing

/// Q W E T Y select tabs, R is RESYNC and SPACE is PLAY; modifiers other than Shift and text editing never trigger them.
struct EditorShortcutTests {
    private func action(_ keyCode: UInt16, command: Bool = false, option: Bool = false, control: Bool = false,
                        typing: Bool = false) -> EditorShortcut? {
        EditorShortcut.action(keyCode: keyCode, command: command, option: option, control: control, typing: typing)
    }

    @Test func qwetyMapsToTabsAndRIsResync() {
        #expect([12, 13, 14, 17, 16].map { action($0) } == [.tab(0), .tab(1), .tab(2), .tab(4), .tab(5)])
        #expect(action(15) == .resync, "R no longer selects Capabilities")
        #expect(EditorShortcut.tabLetters == ["Q", "W", "E", nil, "T", "Y"])
    }

    @Test func spaceIsPlay() {
        #expect(action(49) == .play)
        #expect(action(49, command: true) == nil)
        #expect(action(49, typing: true) == nil, "SPACE types a space while editing")
    }

    @Test func otherKeysAreIgnored() {
        #expect(action(0) == nil)   // A
        #expect(action(36) == nil)  // Return
    }

    @Test func commandOptionControlLeaveTheKeyAlone() {
        #expect(action(15, command: true) == nil)
        #expect(action(15, option: true) == nil)
        #expect(action(15, control: true) == nil)
        #expect(action(12, control: true) == nil)
    }

    @Test func typingInATextFieldIsNeverIntercepted() {
        #expect(action(15, typing: true) == nil, "R types an r while editing")
        #expect(action(13, typing: true) == nil)
    }
}
