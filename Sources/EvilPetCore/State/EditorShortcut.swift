/// Single-key shortcuts in the editor: Q W E T Y select top tabs, R triggers RESYNC, SPACE toggles PLAY. Matched by
/// hardware key code, so they work on any keyboard layout (the Mac also types Hebrew).
public enum EditorShortcut: Equatable, Sendable {
    /// Select the top tab at this 0-based index.
    case tab(Int)
    /// The panel's RESYNC (forget PLAY / RECORD / BYPASS assumptions; sends nothing).
    case resync
    /// PLAY / STOP like a DAW transport, whatever the PLAY latch setting.
    case play

    /// Letter shown on each tab, in tab order; nil = no key (Capabilities gave R to RESYNC).
    public static let tabLetters: [String?] = ["Q", "W", "E", nil, "T", "Y"]
    /// ANSI key codes of the tab letters, in tab order.
    public static let tabKeyCodes: [UInt16?] = [12, 13, 14, nil, 17, 16]
    /// Letter shown next to the RESYNC control.
    public static let resyncLetter = "R"
    /// ANSI key code of R.
    public static let resyncKeyCode: UInt16 = 15
    /// ANSI key code of SPACE.
    public static let playKeyCode: UInt16 = 49

    /// The action a key press triggers, or nil to leave the key alone.
    /// - Parameters:
    ///   - keyCode: hardware key code of the key-down.
    ///   - command, option, control: modifier state; any of them makes it a menu shortcut, not ours.
    ///   - typing: a text field, search box or numeric input is being edited.
    /// - Returns: the shortcut. Shift is allowed (it also drives the SHIFT layer).
    public static func action(keyCode: UInt16, command: Bool, option: Bool, control: Bool, typing: Bool) -> EditorShortcut? {
        guard !command, !option, !control, !typing else { return nil }
        if keyCode == resyncKeyCode { return .resync }
        if keyCode == playKeyCode { return .play }
        return tabKeyCodes.firstIndex(of: keyCode).map { .tab($0) }
    }
}
