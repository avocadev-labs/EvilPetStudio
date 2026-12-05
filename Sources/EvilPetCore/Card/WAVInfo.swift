import Foundation

/// The format facts of a RIFF/WAVE file, read by walking its chunks (DAW exports often put JUNK or
/// bext chunks before `fmt `, so the header is never assumed to be 44 bytes).
public struct WAVInfo: Equatable, Sendable {
    public enum Encoding: Equatable, Sendable {
        case pcm
        case float
        /// Any other WAVE format tag (ADPCM, µ-law, MP3-in-WAV…).
        case other(UInt16)
    }

    public var encoding: Encoding
    public var channels: Int
    public var sampleRate: Int
    public var bitsPerSample: Int
    /// Bytes in the `data` chunk (clamped to what the file really holds).
    public var dataBytes: Int64

    public init(encoding: Encoding, channels: Int, sampleRate: Int, bitsPerSample: Int, dataBytes: Int64) {
        self.encoding = encoding
        self.channels = channels
        self.sampleRate = sampleRate
        self.bitsPerSample = bitsPerSample
        self.dataBytes = dataBytes
    }

    public var frameCount: Int64 {
        let frameBytes = Int64(channels * ((bitsPerSample + 7) / 8))
        return frameBytes > 0 ? dataBytes / frameBytes : 0
    }

    public var duration: Double { sampleRate > 0 ? Double(frameCount) / Double(sampleRate) : 0 }

    public enum ParseError: Error, Equatable {
        case notRIFFWave
        case missingFormat
        case missingData
        case truncated
    }

    private static let extensibleTag: UInt16 = 0xFFFE

    /// Parses a WAV file by reading only its chunk headers and `fmt ` chunk.
    /// - Parameters:
    ///   - fileSize: the file's length in bytes.
    ///   - read: returns up to `length` bytes at `offset` (fewer at the end of the file).
    /// - Returns: the format, or a `ParseError`.
    public static func parse(fileSize: Int64, read: (_ offset: Int64, _ length: Int) throws -> Data) throws -> WAVInfo {
        let header = try read(0, 12)
        guard header.count == 12, header.ascii(0, 4) == "RIFF", header.ascii(8, 4) == "WAVE" else { throw ParseError.notRIFFWave }
        var offset: Int64 = 12
        var format: (tag: UInt16, channels: Int, rate: Int, bits: Int)?
        while offset + 8 <= fileSize {
            let chunk = try read(offset, 8)
            guard chunk.count == 8 else { throw ParseError.truncated }
            let id = chunk.ascii(0, 4)
            let size = Int64(chunk.uint32(4))
            let body = offset + 8
            if id == "fmt " {
                let fmt = try read(body, Int(min(size, 40)))
                guard fmt.count >= 16 else { throw ParseError.truncated }
                var tag = fmt.uint16(0)
                // WAVE_FORMAT_EXTENSIBLE carries the real format in the first 2 bytes of its sub-format GUID.
                if tag == extensibleTag, fmt.count >= 26 { tag = fmt.uint16(24) }
                format = (tag, Int(fmt.uint16(2)), Int(fmt.uint32(4)), Int(fmt.uint16(14)))
            } else if id == "data" {
                guard let format else { throw ParseError.missingFormat }
                let encoding: Encoding = format.tag == 1 ? .pcm : format.tag == 3 ? .float : .other(format.tag)
                return WAVInfo(encoding: encoding, channels: format.channels, sampleRate: format.rate,
                               bitsPerSample: format.bits, dataBytes: min(size, fileSize - body))
            }
            offset = body + size + (size & 1)  // chunks are word-aligned
        }
        throw format == nil ? ParseError.missingFormat : ParseError.missingData
    }

    /// Parses an in-memory WAV file.
    public static func parse(_ data: Data) throws -> WAVInfo {
        try parse(fileSize: Int64(data.count)) { offset, length in
            let start = data.startIndex + Int(offset)
            guard start < data.endIndex else { return Data() }
            return data.subdata(in: start..<min(start + length, data.endIndex))
        }
    }

    /// Parses a WAV file on disk without reading its audio data.
    public static func parse(fileAt url: URL) throws -> WAVInfo {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = Int64(try handle.seekToEnd())
        return try parse(fileSize: size) { offset, length in
            try handle.seek(toOffset: UInt64(offset))
            return try handle.read(upToCount: length) ?? Data()
        }
    }
}

extension Data {
    func ascii(_ offset: Int, _ length: Int) -> String {
        String(decoding: self[(startIndex + offset)..<(startIndex + offset + length)], as: UTF8.self)
    }

    func uint16(_ offset: Int) -> UInt16 {
        UInt16(self[startIndex + offset]) | UInt16(self[startIndex + offset + 1]) << 8
    }

    func uint32(_ offset: Int) -> UInt32 {
        (0..<4).reduce(UInt32(0)) { $0 | UInt32(self[startIndex + offset + $1]) << (8 * UInt32($1)) }
    }
}
