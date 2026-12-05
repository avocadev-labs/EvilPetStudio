import Foundation

/// One OSC 1.0 argument: the four types EVIL PET Link uses.
public enum OSCArgument: Equatable, Sendable {
    case int(Int32)
    case float(Float)
    case string(String)
    case blob(Data)
}

/// An OSC 1.0 message (no bundles): address, type tags and big-endian, 4-byte aligned arguments.
public struct OSCMessage: Equatable, Sendable {
    public let address: String
    public let arguments: [OSCArgument]

    public init(_ address: String, _ arguments: [OSCArgument] = []) {
        self.address = address
        self.arguments = arguments
    }

    /// The datagram bytes.
    public var encoded: Data {
        var data = Data()
        Self.appendString(address, to: &data)
        Self.appendString("," + arguments.map(\.tag).joined(), to: &data)
        for argument in arguments {
            switch argument {
            case .int(let value): Self.appendBigEndian(UInt32(bitPattern: value), to: &data)
            case .float(let value): Self.appendBigEndian(value.bitPattern, to: &data)
            case .string(let value): Self.appendString(value, to: &data)
            case .blob(let value):
                Self.appendBigEndian(UInt32(value.count), to: &data)
                data.append(value)
                data.append(contentsOf: [UInt8](repeating: 0, count: Self.padding(value.count)))
            }
        }
        return data
    }

    /// Parses one datagram; nil for bundles, unknown type tags or truncated data.
    public init?(data: Data) {
        var reader = Reader(bytes: [UInt8](data))
        guard let address = reader.string(), address.hasPrefix("/"),
              let tags = reader.string(), tags.hasPrefix(",") else { return nil }
        var arguments: [OSCArgument] = []
        for tag in tags.dropFirst() {
            switch tag {
            case "i": guard let value = reader.uint32() else { return nil }; arguments.append(.int(Int32(bitPattern: value)))
            case "f": guard let value = reader.uint32() else { return nil }; arguments.append(.float(Float(bitPattern: value)))
            case "s": guard let value = reader.string() else { return nil }; arguments.append(.string(value))
            case "b": guard let value = reader.blob() else { return nil }; arguments.append(.blob(value))
            default: return nil
            }
        }
        self.init(address, arguments)
    }

    private static func padding(_ count: Int) -> Int { (4 - count % 4) % 4 }

    private static func appendString(_ string: String, to data: inout Data) {
        let bytes = Array(string.utf8)
        data.append(contentsOf: bytes)
        // A terminating NUL, then padding to a multiple of four.
        data.append(contentsOf: [UInt8](repeating: 0, count: 1 + padding(bytes.count + 1)))
    }

    private static func appendBigEndian(_ value: UInt32, to data: inout Data) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0

        mutating func uint32() -> UInt32? {
            guard offset + 4 <= bytes.count else { return nil }
            defer { offset += 4 }
            return bytes[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
        }

        mutating func string() -> String? {
            guard offset <= bytes.count, let end = bytes[offset...].firstIndex(of: 0) else { return nil }
            let text = String(decoding: bytes[offset..<end], as: UTF8.self)
            offset = end + 1 + OSCMessage.padding(end + 1 - offset)
            return offset <= bytes.count ? text : nil
        }

        mutating func blob() -> Data? {
            guard let size = uint32().map(Int.init), offset + size <= bytes.count else { return nil }
            defer { offset += size + OSCMessage.padding(size) }
            return Data(bytes[offset..<offset + size])
        }
    }
}

extension OSCArgument {
    var tag: String {
        switch self {
        case .int: return "i"
        case .float: return "f"
        case .string: return "s"
        case .blob: return "b"
        }
    }

    public var int: Int? { if case .int(let value) = self { return Int(value) } else { return nil } }
    public var string: String? { if case .string(let value) = self { return value } else { return nil } }
}
