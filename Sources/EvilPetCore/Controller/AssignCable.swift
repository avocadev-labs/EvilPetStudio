import CoreGraphics

/// One press on LFO ASSIGN = one cable = one release. Driven by explicit mouse events: the cable
/// exists from mouseDown on the key (no click/drag threshold) and the release region alone decides
/// the result: on a knob it assigns that one knob, anywhere else (the key included) it cancels. A
/// release never selects several knobs and never opens the full assignment view.
///
/// ⌘ still held at release = continuous assignment (`isContinuous`): the key stays ready for the
/// next drag and only the cables made in this run are shown (`sessionPicks`). Releasing ⌘ ends it
/// at once; without ⌘, one drag ends the interaction.
public struct AssignCable: Equatable, Sendable {
    /// One assigned knob; `secondary` = the /…* parameter.
    public struct Pick: Equatable, Sendable {
        public let slotID: Int
        public let secondary: Bool

        public init(slotID: Int, secondary: Bool) {
            self.slotID = slotID
            self.secondary = secondary
        }
    }

    /// Where the pointer was released.
    public enum Region: Equatable, Sendable {
        case knob(slotID: Int)
        case elsewhere
    }

    public enum Outcome: Equatable, Sendable {
        /// Nothing to do (an event outside a press).
        case none
        /// Released on a knob: assign it; `secondary` = left Shift (or the SHIFT latch) at release.
        case assign(slotID: Int, secondary: Bool)
        /// Released anywhere else: the cable disappears, nothing changes.
        case cancel
        /// SHIFT held at press + 1 s hold without leaving the key: EXPR, as on the hardware.
        case openExpression
    }

    /// True between mouseDown and mouseUp (or a hold that fired): the new cable is drawn.
    public private(set) var isActive = false
    /// Cable end relative to the press point, in panel points.
    public private(set) var offset: CGSize = .zero
    /// ⌘ was held at the last release and has not been let go: ready for another drag.
    public private(set) var isContinuous = false
    /// Knobs assigned in the current continuous run: the temporary cables, in assignment order.
    public private(set) var sessionPicks: [Pick] = []
    private var shiftAtPress = false

    public init() {}

    public mutating func mouseDown(shift: Bool) {
        isActive = true
        offset = .zero
        shiftAtPress = shift
    }

    public mutating func mouseDragged(to offset: CGSize) {
        guard isActive else { return }
        self.offset = offset
    }

    /// The 1 s hold timer fired. Only SHIFT + hold on the key itself means something (EXPR); it
    /// ends the press, so the later mouseUp does nothing.
    public mutating func holdElapsed(stillOnKey: Bool) -> Outcome {
        guard isActive, shiftAtPress, stillOnKey else { return .none }
        isActive = false
        return .openExpression
    }

    /// One release = at most one assignment. `command` = ⌘ still held: stay ready for the next drag.
    public mutating func mouseUp(over region: Region, shift: Bool, command: Bool) -> Outcome {
        guard isActive else { return .none }
        isActive = false
        offset = .zero
        if command { isContinuous = true } else { endContinuous() }
        guard case .knob(let slotID) = region else { return .cancel }
        let pick = Pick(slotID: slotID, secondary: shift)
        if isContinuous { record(pick) }
        return .assign(slotID: pick.slotID, secondary: pick.secondary)
    }

    /// ⌘ went up (or the app lost focus): leave continuous mode and drop the temporary cables. A drag
    /// still in flight finishes as a plain one-shot drag.
    public mutating func commandReleased() {
        endContinuous()
    }

    private mutating func endContinuous() {
        isContinuous = false
        sessionPicks = []
    }

    /// Re-assigning a knob in the same run replaces its cable rather than doubling it.
    private mutating func record(_ new: Pick) {
        sessionPicks.removeAll { $0.slotID == new.slotID }
        sessionPicks.append(new)
    }
}
