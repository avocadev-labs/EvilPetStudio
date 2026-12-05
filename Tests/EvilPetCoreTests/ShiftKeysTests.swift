@testable import EvilPetCore
import Foundation
import Testing

/// Only the left Shift key drives the EVIL PET SHIFT layer.
@MainActor
struct ShiftKeysTests {
    private let genericShift: UInt = 0x0002_0000  // NSEvent.ModifierFlags.shift

    @Test func leftShiftCountsRightShiftDoesNot() {
        #expect(ShiftKeys.isLeftShiftHeld(genericShift | ShiftKeys.leftShiftMask))
        #expect(!ShiftKeys.isLeftShiftHeld(genericShift | ShiftKeys.rightShiftMask), "right Shift alone never activates the layer")
        #expect(ShiftKeys.isLeftShiftHeld(genericShift | ShiftKeys.leftShiftMask | ShiftKeys.rightShiftMask))
        #expect(!ShiftKeys.isLeftShiftHeld(0))
    }

    @Test func effectiveShiftIsLatchOrLeftShift() {
        let controller = StudioController(store: PreferenceStore(defaults: .init(suiteName: "evilpet.tests.shiftkeys")!))
        defer { UserDefaults.standard.removePersistentDomain(forName: "evilpet.tests.shiftkeys") }
        controller.shiftKeyHeld = ShiftKeys.isLeftShiftHeld(genericShift | ShiftKeys.rightShiftMask)
        #expect(!controller.shiftActive)
        controller.shiftLatched = true
        #expect(controller.shiftActive, "the virtual latch is independent of the keyboard")
        controller.shiftKeyHeld = ShiftKeys.isLeftShiftHeld(genericShift | ShiftKeys.leftShiftMask)
        controller.shiftKeyHeld = false
        #expect(controller.shiftActive && controller.shiftLatched, "releasing left Shift never clears the latch")
    }
}
