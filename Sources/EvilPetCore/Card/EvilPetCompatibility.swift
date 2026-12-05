import Foundation

/// Whether the EVIL PET can load a WAV file, by the official manual (fw 1.29, LOAD WAV / SAVE WAV,
/// p. 19-20, and the specifications):
/// - PCM, 16 or 24 bit, 44.1 / 48 / 96 kHz; left and right are summed to mono on load.
/// - Everything is converted to the native 24-bit 48 kHz mono buffer; only resampling is slow, so
///   48 kHz files load fastest. The PET itself saves mono 24-bit 48 kHz.
/// - The buffer holds at most 10 minutes.
public struct WAVCompatibility: Equatable, Sendable {
    public enum Level: Int, Comparable, Sendable {
        /// 48 kHz 24-bit mono: exactly the PET's native buffer format.
        case native
        /// Loads, with the notes listed (resampling, mono sum, length).
        case loads
        /// The manual's supported formats exclude it.
        case unsupported

        public static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public var level: Level
    /// Human-readable reasons, most serious first.
    public var notes: [String]

    public init(level: Level, notes: [String]) {
        self.level = level
        self.notes = notes
    }

    /// True when converting to 48 kHz 24-bit mono changes something.
    public var benefitsFromConversion: Bool { level != .native }
}

public enum EvilPetCompatibility {
    public static let supportedBitDepths: Set<Int> = [16, 24]
    public static let supportedSampleRates: Set<Int> = [44_100, 48_000, 96_000]
    public static let nativeSampleRate = 48_000
    public static let nativeBitDepth = 24
    /// Manual specification: "max. 10 minutes buffer size".
    public static let maxBufferSeconds: Double = 600

    /// Checks a parsed WAV against the manual's LOAD WAV rules.
    /// - Parameter info: the file's format.
    /// - Returns: native, loads (with notes), or unsupported (with reasons).
    public static func check(_ info: WAVInfo) -> WAVCompatibility {
        var errors: [String] = []
        var notes: [String] = []
        switch info.encoding {
        case .pcm: break
        case .float: errors.append("32-bit float — the PET loads PCM only")
        case .other(let tag): errors.append("Compressed WAV (format \(tag)) — the PET loads PCM only")
        }
        if info.encoding == .pcm, !supportedBitDepths.contains(info.bitsPerSample) {
            errors.append("\(info.bitsPerSample)-bit — the PET loads 16 or 24 bit")
        }
        if !supportedSampleRates.contains(info.sampleRate) {
            errors.append("\(Self.rate(info.sampleRate)) — the PET loads 44.1, 48 or 96 kHz")
        } else if info.sampleRate != nativeSampleRate {
            notes.append("\(Self.rate(info.sampleRate)) is resampled to 48 kHz on load (slower)")
        }
        switch info.channels {
        case 1: break
        case 2: notes.append("Stereo — L and R are summed to mono on load")
        default: errors.append("\(info.channels) channels — the PET loads mono or stereo")
        }
        if info.duration > maxBufferSeconds {
            notes.append("Longer than the 10-minute buffer")
        }
        if errors.isEmpty, info.bitsPerSample != nativeBitDepth {
            notes.append("\(info.bitsPerSample)-bit — the buffer is 24-bit")
        }
        if !errors.isEmpty { return WAVCompatibility(level: .unsupported, notes: errors + notes) }
        return WAVCompatibility(level: notes.isEmpty ? .native : .loads, notes: notes)
    }

    /// Filename problems for the card (FAT32/exFAT naming; the PET's 5×7 screen font).
    /// - Parameter name: the file name with extension.
    /// - Returns: problems, empty when the name is fine.
    public static func nameIssues(_ name: String) -> [String] {
        var issues: [String] = []
        if name.unicodeScalars.contains(where: { CardNaming.forbiddenScalars.contains($0) }) {
            issues.append("Name has characters FAT cards do not allow")
        }
        if name.unicodeScalars.contains(where: { !$0.isASCII }) {
            issues.append("Non-ASCII characters may not show on the PET's screen")
        }
        return issues
    }

    private static func rate(_ hz: Int) -> String {
        let khz = Double(hz) / 1000
        return khz == khz.rounded() ? "\(Int(khz)) kHz" : String(format: "%.1f kHz", khz)
    }
}
