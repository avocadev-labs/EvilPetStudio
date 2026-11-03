import CoreGraphics
import EvilPetCore
import Testing

struct AssignCableTests {
    @Test func mouseDownStartsTheCableImmediately() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        #expect(cable.isActive)
        #expect(cable.offset == .zero)
    }

    @Test func dragThenReleaseOnKnobAssignsPrimaryAndEnds() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        cable.mouseDragged(to: CGSize(width: 40, height: -120))
        #expect(cable.offset == CGSize(width: 40, height: -120))
        #expect(cable.mouseUp(over: .knob(slotID: 3), shift: false, command: false) == .assign(slotID: 3, secondary: false))
        #expect(!cable.isActive)
        #expect(!cable.isContinuous)
        #expect(cable.sessionPicks.isEmpty)
        #expect(cable.mouseUp(over: .knob(slotID: 4), shift: false, command: false) == .none, "no second assignment without a new press")
    }

    @Test func shiftAtReleaseSelectsSecondary() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        #expect(cable.mouseUp(over: .knob(slotID: 5), shift: true, command: false) == .assign(slotID: 5, secondary: true))
    }

    @Test func releaseOffAKnobCancels() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        cable.mouseDragged(to: CGSize(width: 300, height: 300))
        #expect(cable.mouseUp(over: .elsewhere, shift: false, command: false) == .cancel)
        #expect(!cable.isActive)
    }

    @Test func clickOnTheKeyCancelsAndNeverOpensTheFullView() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        #expect(cable.mouseUp(over: .elsewhere, shift: false, command: false) == .cancel)
    }

    @Test func eventsOutsideAPressDoNothing() {
        var cable = AssignCable()
        cable.mouseDragged(to: CGSize(width: 5, height: 5))
        #expect(cable.offset == .zero)
        #expect(cable.mouseUp(over: .knob(slotID: 1), shift: false, command: false) == .none)
    }

    @Test func shiftHoldOnKeyOpensExpressionAndSwallowsTheRelease() {
        var cable = AssignCable()
        cable.mouseDown(shift: true)
        #expect(cable.holdElapsed(stillOnKey: true) == .openExpression)
        #expect(cable.mouseUp(over: .elsewhere, shift: true, command: false) == .none)
    }

    @Test func holdWithoutShiftOrAwayFromKeyKeepsTheCable() {
        var plain = AssignCable()
        plain.mouseDown(shift: false)
        #expect(plain.holdElapsed(stillOnKey: true) == .none)
        #expect(plain.isActive)

        var moved = AssignCable()
        moved.mouseDown(shift: true)
        #expect(moved.holdElapsed(stillOnKey: false) == .none)
        #expect(moved.mouseUp(over: .knob(slotID: 2), shift: true, command: false) == .assign(slotID: 2, secondary: true))
    }

    @Test func commandHeldChainsOneAssignmentPerDrag() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        #expect(cable.mouseUp(over: .knob(slotID: 1), shift: false, command: true) == .assign(slotID: 1, secondary: false))
        #expect(cable.isContinuous)
        cable.mouseDown(shift: false)
        #expect(cable.offset == .zero, "each drag is a new cable from the key")
        #expect(cable.mouseUp(over: .knob(slotID: 2), shift: true, command: true) == .assign(slotID: 2, secondary: true))
        #expect(cable.sessionPicks == [.init(slotID: 1, secondary: false), .init(slotID: 2, secondary: true)])
    }

    @Test func commandReleaseIsNeverAMultiAssign() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 1), shift: false, command: true)
        cable.mouseDown(shift: false)
        #expect(cable.mouseUp(over: .knob(slotID: 2), shift: false, command: true) == .assign(slotID: 2, secondary: false),
                "only the knob under the release")
    }

    @Test func cancelledDragWithCommandHeldStaysReady() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 1), shift: false, command: true)
        cable.mouseDown(shift: false)
        #expect(cable.mouseUp(over: .elsewhere, shift: false, command: true) == .cancel)
        #expect(cable.isContinuous)
        #expect(cable.sessionPicks.map(\.slotID) == [1])

        var fresh = AssignCable()
        fresh.mouseDown(shift: false)
        #expect(fresh.mouseUp(over: .elsewhere, shift: false, command: true) == .cancel)
        #expect(fresh.isContinuous, "⌘ held at any release keeps the key ready")
    }

    @Test func reassigningAKnobInTheRunReplacesItsCable() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 4), shift: false, command: true)
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 4), shift: true, command: true)
        #expect(cable.sessionPicks == [.init(slotID: 4, secondary: true)])
    }

    @Test func releasingCommandEndsTheRunAndHidesItsCables() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 3), shift: false, command: true)
        cable.commandReleased()
        #expect(!cable.isContinuous)
        #expect(cable.sessionPicks.isEmpty)
    }

    @Test func releaseWithoutCommandEndsTheRun() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 3), shift: false, command: true)
        cable.mouseDown(shift: false)
        #expect(cable.mouseUp(over: .knob(slotID: 6), shift: false, command: false) == .assign(slotID: 6, secondary: false))
        #expect(!cable.isContinuous)
        #expect(cable.sessionPicks.isEmpty)
    }

    @Test func commandReleasedMidDragFinishesAsAPlainDrag() {
        var cable = AssignCable()
        cable.mouseDown(shift: false)
        _ = cable.mouseUp(over: .knob(slotID: 1), shift: false, command: true)
        cable.mouseDown(shift: false)
        cable.commandReleased()
        #expect(cable.isActive)
        #expect(cable.mouseUp(over: .knob(slotID: 2), shift: false, command: false) == .assign(slotID: 2, secondary: false))
        #expect(!cable.isContinuous)
    }
}
