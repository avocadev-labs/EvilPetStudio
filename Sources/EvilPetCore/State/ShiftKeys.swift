/// Keyboard SHIFT for the EVIL PET layer: only the LEFT Shift key counts. macOS reports which
/// physical Shift is down through device-dependent bits in every event's modifier flags
/// (IOKit NX_DEVICELSHIFTKEYMASK / NX_DEVICERSHIFTKEYMASK), so key, mouse and scroll events can
/// all be read the same way. Both Shift keys keep their normal macOS behaviour.
public enum ShiftKeys {
    /// Device bit for the left Shift key.
    public static let leftShiftMask: UInt = 0x0000_0002
    /// Device bit for the right Shift key (never drives the layer).
    public static let rightShiftMask: UInt = 0x0000_0004
    /// Key codes of the two Shift keys (kVK_Shift, kVK_RightShift).
    public static let leftShiftKeyCode: UInt16 = 56
    public static let rightShiftKeyCode: UInt16 = 60

    /// - Parameter modifierFlags: an event's raw modifier flags.
    /// - Returns: whether the left Shift key is held.
    public static func isLeftShiftHeld(_ modifierFlags: UInt) -> Bool { modifierFlags & leftShiftMask != 0 }
}
