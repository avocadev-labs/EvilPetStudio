/// The four function keys under the display (manual p. 10, keys 20–23).
public enum FunctionKeyID: String, CaseIterable, Sendable {
    case clear, random, lfoAssign, lfoSelect
}

/// How a panel key was pressed. SHIFT is the effective SHIFT (virtual latch OR keyboard Shift) at
/// the moment the key went down, as on the hardware where SHIFT is held first.
public enum PressKind: Equatable, Sendable {
    case click, hold, shiftClick, shiftHold

    /// Seconds a key must stay down for a "1 second press" (manual: CLEAR, SHIFT + CLEAR,
    /// SHIFT + LFO ASSIGN, SHIFT + LFO SELECT, SHIFT + PLAY / RECORD / BYPASS).
    public static let holdSeconds = 1.0

    /// - Parameters: shift: effective SHIFT when the key went down; held: the key stayed down `holdSeconds`.
    public init(shift: Bool, held: Bool) {
        switch (shift, held) {
        case (false, false): self = .click
        case (false, true): self = .hold
        case (true, false): self = .shiftClick
        case (true, true): self = .shiftHold
        }
    }
}

/// What the editor does for a function-key press. Each case says whether the PET itself is
/// addressed: only `.randomize` and `.initParameters` send CCs the device acts on (as software
/// equivalents); nothing here is the device's own internal function.
public enum FunctionAction: Equatable, Sendable {
    /// A hardware-only function with no MIDI command: nothing is sent, the text explains why.
    case hardwareOnly(String)
    /// The press needs a different timing (e.g. "hold 1 s"); nothing happens.
    case hint(String)
    /// Software INIT: default values for the sound CCs (both layers), with undo. Buffer untouched.
    /// Not bound to a press (SHIFT + CLEAR clears the LFOs); reached from CLEAR's right-click menu.
    case initParameters
    /// Software RANDOM: random values for the sound CCs except MIX and /VOLUME*, with undo.
    case randomize
    /// Software R.MOD: random software-LFO assignments for the selected LFO, with undo.
    case randomModulation
    /// Show / hide the lines of every software LFO assignment (assigning itself is a drag).
    case toggleAssignMode
    /// Open the expression (CC1) panel.
    case openExpression
    /// Select the next LFO (editor selection; the PET's own selection cannot be set over MIDI).
    case cycleLFO
    /// Remove the selected software LFO's assignments, with undo.
    case clearSelectedLFO
    /// Remove the assignments of every software LFO, with undo.
    case clearAllLFOs

    /// The manual's behaviour (p. 10) mapped to what the editor can honestly do.
    public static func action(for key: FunctionKeyID, _ press: PressKind) -> FunctionAction {
        switch (key, press) {
        case (.clear, .click):
            return .hint("Hold CLEAR for 1 second to delete the sample.")
        case (.clear, .hold):
            return .hardwareOnly("CLEAR: a 1 s press on the PET deletes the sample. "
                + "There is no MIDI command for it, so nothing was sent. Use the PET's own CLEAR/UP key.")
        case (.clear, .shiftClick):
            return .hint("Hold SHIFT + CLEAR for 1 second to clear every LFO assignment.")
        case (.clear, .shiftHold):
            return .clearAllLFOs
        case (.random, .click), (.random, .hold):
            return .randomize
        case (.random, .shiftClick), (.random, .shiftHold):
            return .randomModulation
        case (.lfoAssign, .click), (.lfoAssign, .hold):
            return .toggleAssignMode
        case (.lfoAssign, .shiftClick):
            return .hint("Hold SHIFT + LFO ASSIGN for 1 second for EXPR.")
        case (.lfoAssign, .shiftHold):
            return .openExpression
        case (.lfoSelect, .click), (.lfoSelect, .hold):
            return .cycleLFO
        case (.lfoSelect, .shiftClick):
            return .hint("Hold SHIFT + LFO SELECT for 1 second to clear the selected LFO's assignments.")
        case (.lfoSelect, .shiftHold):
            return .clearSelectedLFO
        }
    }
}
