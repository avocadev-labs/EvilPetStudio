import Foundation

/// Writes the EVIL PET's native buffer format: canonical 44-byte header, PCM, 24-bit little-endian,
/// mono, 48 kHz (what the PET's own SAVE WAV produces). No extra chunks, so nothing for the
/// firmware's parser to skip.
public enum WAVEncoder {
    /// - Parameters:
    ///   - samples: mono samples, -1…1 (clipped outside).
    ///   - sampleRate: defaults to 48 kHz.
    /// - Returns: the complete WAV file.
    public static func pcm24Mono(_ samples: [Float], sampleRate: Int = EvilPetCompatibility.nativeSampleRate) -> Data {
        let dataBytes = samples.count * 3
        var out = Data(capacity: 44 + dataBytes)
        out.append(contentsOf: Array("RIFF".utf8)); out.appendLE(UInt32(36 + dataBytes))
        out.append(contentsOf: Array("WAVE".utf8))
        out.append(contentsOf: Array("fmt ".utf8)); out.appendLE(UInt32(16))
        out.appendLE(UInt16(1)); out.appendLE(UInt16(1))                     // PCM, mono
        out.appendLE(UInt32(sampleRate)); out.appendLE(UInt32(sampleRate * 3)) // rate, byte rate
        out.appendLE(UInt16(3)); out.appendLE(UInt16(24))                     // block align, bits
        out.append(contentsOf: Array("data".utf8)); out.appendLE(UInt32(dataBytes))
        var bytes = [UInt8](repeating: 0, count: dataBytes)
        for (index, sample) in samples.enumerated() {
            let value = Int32((max(-1, min(1, sample)) * 8_388_607).rounded())
            bytes[index * 3] = UInt8(truncatingIfNeeded: value)
            bytes[index * 3 + 1] = UInt8(truncatingIfNeeded: value >> 8)
            bytes[index * 3 + 2] = UInt8(truncatingIfNeeded: value >> 16)
        }
        out.append(contentsOf: bytes)
        return out
    }

    /// Averages channels to mono. The PET sums L+R itself; averaging keeps a full-scale stereo file
    /// from clipping.
    /// - Parameter channels: one array per channel, equal lengths.
    public static func mixToMono(_ channels: [[Float]]) -> [Float] {
        guard let first = channels.first else { return [] }
        guard channels.count > 1 else { return first }
        let scale = 1 / Float(channels.count)
        return (0..<first.count).map { frame in channels.reduce(0) { $0 + $1[frame] } * scale }
    }

    /// Peak level per column, 0…1, for an OLED waveform `columns` wide.
    public static func peaks(_ samples: [Float], columns: Int) -> [Float] {
        guard columns > 0, !samples.isEmpty else { return Array(repeating: 0, count: max(columns, 0)) }
        return (0..<columns).map { column in
            let start = column * samples.count / columns
            let end = max(start + 1, (column + 1) * samples.count / columns)
            return min(1, samples[start..<min(end, samples.count)].reduce(0) { max($0, abs($1)) })
        }
    }
}

extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
