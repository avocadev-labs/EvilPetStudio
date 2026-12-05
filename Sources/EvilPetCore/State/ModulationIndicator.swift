import Foundation

/// Which layers of one knob a software LFO modulates, for the knob's modulation LED: blue = the
/// primary parameter, red = the SHIFT (/…*) parameter, split blue/red = both, grey = neither.
/// Derived from the saved assignments only, never from whether SHIFT is held right now.
public enum ModulationIndicator: Equatable, Sendable {
    case none
    case primary
    case secondary
    case both

    /// - Parameters:
    ///   - slot: the panel knob.
    ///   - lfo: the software LFO whose assignments are shown (the selected one).
    /// - Returns: the knob's modulation state; a 0 % assignment modulates nothing, so it does not count.
    public static func of(_ slot: KnobSlot, in lfo: SoftwareLFO) -> ModulationIndicator {
        let active = Set(lfo.assignments.filter { $0.depthPercent != 0 }.map(\.destination))
        // Only the LFO SPEED knob's parameters depend on the LFO, and they are never destinations.
        let primary = active.contains(slot.parameter(shift: false, lfo: .lfo1))
        let secondary = active.contains(slot.parameter(shift: true, lfo: .lfo1))
        switch (primary, secondary) {
        case (true, true): return .both
        case (true, false): return .primary
        case (false, true): return .secondary
        case (false, false): return .none
        }
    }
}
