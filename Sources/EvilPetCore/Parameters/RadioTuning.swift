/// The FM tuner's frequency for CC97 (fw 1.63 code: 76 + 32·v/127 MHz, i.e. 76–108 MHz).
public enum RadioTuning {
    public static let range = 76.0...108.0

    /// - Parameter value: CC97 value 0…127.
    /// - Returns: the tuned frequency in MHz.
    public static func megahertz(_ value: UInt8) -> Double { 76 + 32 * Double(min(value, 127)) / 127 }

    /// "87.7" — one decimal, as on the PET's screen.
    public static func label(_ value: UInt8) -> String { String(format: "%.1f", megahertz(value)) }
}
