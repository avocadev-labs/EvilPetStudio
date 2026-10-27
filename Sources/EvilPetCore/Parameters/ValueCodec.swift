/// Converts between 7-bit CC values, normalized positions and human-readable text.
public enum ValueCodec {
    /// Clamps any integer to the 7-bit MIDI range.
    public static func clamp(_ value: Int) -> UInt8 { UInt8(max(0, min(127, value))) }

    /// Maps a normalized 0…1 position to a CC value (rounded, clamped).
    public static func ccValue(normalized: Double) -> UInt8 {
        guard normalized.isFinite else { return 0 }
        return clamp(Int((normalized * 127).rounded()))
    }

    /// Maps a CC value to a normalized 0…1 position.
    public static func normalized(_ value: UInt8) -> Double { Double(min(value, 127)) / 127 }

    /// Result of decoding a discrete CC value into one of its documented options.
    public struct BandMatch: Equatable, Sendable {
        public let index: Int
        /// False when the value falls in an undocumented gap and the nearest band was used.
        public let isDocumented: Bool
    }

    /// Finds the band containing `value`, or the nearest band for undocumented gaps.
    /// - Parameters:
    ///   - value: Received CC value.
    ///   - bands: The parameter's documented bands (must be non-empty).
    /// - Returns: Matched band index and whether the value was inside a documented range.
    public static func band(for value: UInt8, in bands: [DiscreteBand]) -> BandMatch {
        if let index = bands.firstIndex(where: { $0.range.contains(value) }) {
            return BandMatch(index: index, isDocumented: true)
        }
        let distances = bands.map { band -> Int in
            value < band.range.lowerBound ? Int(band.range.lowerBound) - Int(value) : Int(value) - Int(band.range.upperBound)
        }
        let nearest = distances.indices.min { distances[$0] < distances[$1] } ?? 0
        return BandMatch(index: nearest, isDocumented: false)
    }

    /// Canonical value to transmit for a toggle.
    public static func toggleValue(_ on: Bool) -> UInt8 { on ? 127 : 0 }

    /// Reads a toggle value per the chart: 0…63 = OFF, 64…127 = ON.
    public static func isOn(_ value: UInt8) -> Bool { value >= 64 }

    /// Short display string for a value of the given parameter.
    public static func display(_ value: UInt8, for definition: ParameterDefinition) -> String {
        switch definition.kind {
        case .continuous:
            return "\(Int((normalized(value) * 100).rounded()))%"
        case .bipolar:
            let centred = (Double(value) - 64) / (value >= 64 ? 63 : 64) * 100
            let rounded = Int(centred.rounded())
            return rounded > 0 ? "+\(rounded)" : "\(rounded)"
        case .volumePercent:
            return "\(value)%"
        case .toggle:
            return isOn(value) ? "ON" : "OFF"
        case .discrete(let bands):
            let match = band(for: value, in: bands)
            let name = bands[match.index].name
            return match.isDocumented ? name : "\(name)?"
        }
    }
}
