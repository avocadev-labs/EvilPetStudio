import Foundation

/// An EVIL PET firmware update file (`evilpetXpYY.fw`): a 512-byte STM32 v2 header followed by the
/// image. The PET's updater checks only the "STM2" magic, the size and a byte-sum checksum, and then
/// flashes the whole file, so the app checks the same three things before a file reaches the card.
public struct FirmwareImage: Equatable, Sendable {
    public enum Failure: LocalizedError, Equatable {
        case notFirmwareName(String)
        case tooShort
        case badMagic
        case lengthMismatch(header: Int, actual: Int)
        case tooLarge
        case checksumMismatch

        public var errorDescription: String? {
            switch self {
            case .notFirmwareName(let name): return "“\(name)” is not named like an EVIL PET update (evilpet1p72.fw)."
            case .tooShort: return "The file is shorter than a firmware header."
            case .badMagic: return "The file has no STM2 firmware header."
            case .lengthMismatch(let header, let actual):
                return "The header says \(header) bytes of image but the file holds \(actual): it is truncated or not a firmware."
            case .tooLarge: return "The image is larger than the PET's 16 MB limit."
            case .checksumMismatch: return "The checksum does not match: the file is damaged."
            }
        }
    }

    static let headerSize = 512
    static let maxSize = 16 * 1024 * 1024
    private static let magic = Data("STM2".utf8)
    private static let checksumOffset = 0x44
    private static let lengthOffset = 0x4C

    /// "1.72" for `evilpet1p72.fw`.
    public let version: String
    /// Image bytes after the header.
    public let imageLength: Int

    /// Whether `name` is a firmware file (`.fw`, any case), not a macOS `._` sidecar. Used to route
    /// drops and to find older updates in the card root, so a renamed update is never left beside a new one.
    public static func isUpdateFile(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasSuffix(".fw") && !lower.hasPrefix("._")
    }

    /// The official name `evilpetXpYY.fw` found anywhere in `name` (so `_evilpet1p72.fw` or
    /// `evilpet1p72 (1).fw` still work), or nil when the name carries no version.
    public static func canonicalName(for name: String) -> String? {
        versionParts(name).map { "evilpet\($0.major)p\($0.minor).fw" }
    }

    /// "1.72" for `evilpet1p72.fw`, or nil when the name carries no version.
    public static func version(fromName name: String) -> String? {
        versionParts(name).map { "\($0.major).\($0.minor)" }
    }

    /// The digits around the `p` in `evilpetXpYY`, case-insensitive, anywhere in an update file name.
    private static func versionParts(_ name: String) -> (major: Substring, minor: Substring)? {
        let lower = name.lowercased()
        guard isUpdateFile(name), let range = lower.range(of: "evilpet[0-9]+p[0-9]+", options: .regularExpression) else { return nil }
        let digits = lower[range].dropFirst("evilpet".count).split(separator: "p")
        return (digits[0], digits[1])
    }

    /// Checks a firmware file the way the PET's updater does.
    /// - Parameters:
    ///   - data: the whole file.
    ///   - name: its file name; the version comes from it.
    /// - Returns: the checked image.
    public static func validate(_ data: Data, name: String) throws -> FirmwareImage {
        guard let version = version(fromName: name) else { throw Failure.notFirmwareName(name) }
        guard data.count >= headerSize else { throw Failure.tooShort }
        guard data.prefix(4) == magic else { throw Failure.badMagic }
        let length = Int(word(data, at: lengthOffset))
        guard data.count <= maxSize, length + headerSize <= maxSize else { throw Failure.tooLarge }
        guard length == data.count - headerSize else { throw Failure.lengthMismatch(header: length, actual: data.count - headerSize) }
        let sum = data.dropFirst(headerSize).reduce(UInt32(0)) { $0 &+ UInt32($1) }
        guard sum == word(data, at: checksumOffset) else { throw Failure.checksumMismatch }
        return FirmwareImage(version: version, imageLength: length)
    }

    /// Little-endian UInt32 at `offset`.
    private static func word(_ data: Data, at offset: Int) -> UInt32 {
        let start = data.startIndex + offset
        return data[start..<start + 4].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }
    }
}
