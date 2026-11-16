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

    /// Whether `name` is an update file the PET picks up from the card root (`evilpet*.fw`, any case).
    public static func isFirmwareName(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasPrefix("evilpet") && lower.hasSuffix(".fw") && !lower.hasPrefix("._")
    }

    /// The version in an update file name, or nil when the name does not follow `evilpetXpYY.fw`.
    public static func version(fromName name: String) -> String? {
        let lower = name.lowercased()
        guard isFirmwareName(name) else { return nil }
        let core = lower.dropFirst("evilpet".count).dropLast(".fw".count)
        let parts = core.split(separator: "p", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        return "\(parts[0]).\(parts[1])"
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
