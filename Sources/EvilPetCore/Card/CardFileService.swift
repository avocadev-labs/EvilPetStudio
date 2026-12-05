import AVFoundation
import Foundation

/// File operations on the mounted card. Every write lands under a hidden temporary name first and
/// is moved to its final name only after it is complete, and a final name that already exists is
/// never replaced. Copies carry file data only, and the `._` AppleDouble sidecar that macOS adds on
/// FAT / exFAT for any extended attribute (even the system's own com.apple.provenance on a new
/// file, verified on a FAT32 image) is removed, so the PET's browser does not list `._NAME.WAV`.
/// Runs off the main thread.
public enum CardFileService {
    public enum Failure: LocalizedError, Equatable {
        case exists(String)
        case incomplete(String)
        case decode(String)

        public var errorDescription: String? {
            switch self {
            case .exists(let name): return "“\(name)” already exists — nothing was replaced."
            case .incomplete(let name): return "Copy of “\(name)” was incomplete and was removed."
            case .decode(let name): return "Could not decode “\(name)”."
            }
        }
    }

    /// Copies `source` into `folder` as `name` (data only, no extended attributes).
    /// - Returns: the new file.
    public static func copy(_ source: URL, into folder: URL, as name: String) throws -> URL {
        let staging = stagingURL(in: folder)
        defer { try? FileManager.default.removeItem(at: staging) }
        guard copyfile(source.path, staging.path, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: staging.path])
        }
        guard size(of: staging) == size(of: source) else { throw Failure.incomplete(name) }
        return try publish(staging, in: folder, as: name)
    }

    /// Writes `data` into `folder` as `name`.
    public static func write(_ data: Data, into folder: URL, as name: String) throws -> URL {
        let staging = stagingURL(in: folder)
        defer { try? FileManager.default.removeItem(at: staging) }
        try data.write(to: staging)
        guard size(of: staging) == Int64(data.count) else { throw Failure.incomplete(name) }
        return try publish(staging, in: folder, as: name)
    }

    /// Renames in place. A case-only rename goes through a temporary name, because FAT sees the
    /// old and new names as the same file.
    public static func rename(_ url: URL, to name: String) throws -> URL {
        let target = url.deletingLastPathComponent().appendingPathComponent(name)
        if CardNaming.same(url.lastPathComponent, name) {
            let staging = stagingURL(in: url.deletingLastPathComponent())
            try FileManager.default.moveItem(at: url, to: staging)
            try FileManager.default.moveItem(at: staging, to: target)
            removeSidecar(of: target)
            return target
        }
        guard !FileManager.default.fileExists(atPath: target.path) else { throw Failure.exists(name) }
        try FileManager.default.moveItem(at: url, to: target)
        removeSidecar(of: target)
        return target
    }

    /// Moves `url` into `folder`, keeping its name.
    public static func move(_ url: URL, into folder: URL) throws -> URL {
        let target = folder.appendingPathComponent(url.lastPathComponent)
        guard !FileManager.default.fileExists(atPath: target.path) else { throw Failure.exists(url.lastPathComponent) }
        try FileManager.default.moveItem(at: url, to: target)
        removeSidecar(of: target)
        return target
    }

    public static func makeFolder(_ name: String, in folder: URL) throws -> URL {
        let target = folder.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        removeSidecar(of: target)
        return target
    }

    /// Decodes any file Core Audio reads and renders the PET's native buffer: 48 kHz, 24-bit PCM,
    /// mono (channels averaged). The source is only read.
    public static func convertToNative(_ source: URL) throws -> Data {
        let (mono, rate) = try readMono(source)
        let native = Double(EvilPetCompatibility.nativeSampleRate)
        return WAVEncoder.pcm24Mono(rate == native ? mono : try resample(mono, from: rate, to: native, name: source.lastPathComponent))
    }

    /// Peak per column for the OLED waveform, read in blocks so long files stay light.
    public static func peaks(of url: URL, columns: Int) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let total = max(file.length, 1)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65_536) else { throw Failure.decode(url.lastPathComponent) }
        var peaks = [Float](repeating: 0, count: columns)
        var position: AVAudioFramePosition = 0
        while position < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            for frame in 0..<Int(buffer.frameLength) {
                let column = Int((position + AVAudioFramePosition(frame)) * AVAudioFramePosition(columns) / total)
                for channel in 0..<Int(buffer.format.channelCount) {
                    peaks[min(column, columns - 1)] = max(peaks[min(column, columns - 1)], abs(channels[channel][frame]))
                }
            }
            position += AVAudioFramePosition(buffer.frameLength)
        }
        return peaks.map { min($0, 1) }
    }

    // MARK: Private

    private static func readMono(_ url: URL) throws -> (samples: [Float], rate: Double) {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw Failure.decode(url.lastPathComponent)
        }
        try file.read(into: buffer)
        guard let data = buffer.floatChannelData else { throw Failure.decode(url.lastPathComponent) }
        let channels = (0..<Int(format.channelCount)).map { Array(UnsafeBufferPointer(start: data[$0], count: Int(buffer.frameLength))) }
        return (WAVEncoder.mixToMono(channels), format.sampleRate)
    }

    private static func resample(_ samples: [Float], from rate: Double, to target: Double, name: String) throws -> [Float] {
        guard let input = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let output = AVAudioFormat(standardFormatWithSampleRate: target, channels: 1),
              let converter = AVAudioConverter(from: input, to: output),
              let source = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(max(samples.count, 1))) else {
            throw Failure.decode(name)
        }
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        source.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        var result: [Float] = []
        result.reserveCapacity(Int(Double(samples.count) * target / rate) + 1)
        var supplied = false
        while true {
            guard let chunk = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: 65_536) else { throw Failure.decode(name) }
            var error: NSError?
            let status = converter.convert(to: chunk, error: &error) { _, inputStatus in
                if supplied { inputStatus.pointee = .endOfStream; return nil }
                supplied = true
                inputStatus.pointee = .haveData
                return source
            }
            if let error { throw error }
            result.append(contentsOf: UnsafeBufferPointer(start: chunk.floatChannelData![0], count: Int(chunk.frameLength)))
            if status == .endOfStream || status == .error || chunk.frameLength == 0 { break }
        }
        return result
    }

    private static func stagingURL(in folder: URL) -> URL {
        folder.appendingPathComponent(".evilpet-studio-\(UUID().uuidString).tmp")
    }

    /// Moves a finished staging file to its final name, refusing to replace anything.
    private static func publish(_ staging: URL, in folder: URL, as name: String) throws -> URL {
        let target = folder.appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: target.path) else { throw Failure.exists(name) }
        try FileManager.default.moveItem(at: staging, to: target)
        removeSidecar(of: target)
        return target
    }

    /// The AppleDouble header every `._` sidecar starts with.
    private static let appleDoubleMagic = Data([0x00, 0x05, 0x16, 0x07])

    /// `._NAME` next to `url` when it really is an AppleDouble sidecar (checked by its header).
    public static func sidecar(of url: URL) -> URL? {
        let candidate = url.deletingLastPathComponent().appendingPathComponent("._" + url.lastPathComponent)
        guard let handle = try? FileHandle(forReadingFrom: candidate) else { return nil }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 4)) == appleDoubleMagic ? candidate : nil
    }

    /// Deletes the sidecar of `url`, if any (no-op on APFS / HFS+, which keep attributes inline).
    public static func removeSidecar(of url: URL) {
        if let sidecar = sidecar(of: url) { try? FileManager.default.removeItem(at: sidecar) }
    }

    /// Every AppleDouble sidecar under `root`, orphaned or not (checked by header, not by name only).
    public static func sidecars(under root: URL) -> [URL] {
        rawNames(in: root).flatMap { name -> [URL] in
            let url = root.appendingPathComponent(name)
            if name.hasPrefix("._") {
                let data = root.appendingPathComponent(String(name.dropFirst(2)))
                return sidecar(of: data) == url ? [url] : []
            }
            var isDirectory: ObjCBool = false
            guard !name.hasPrefix("."), FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else { return [] }
            return sidecars(under: url)
        }
    }

    /// A folder's entries as the file system has them. FileManager hides `._` files, but the PET's
    /// browser does not, so this reads the directory directly.
    public static func rawNames(in folder: URL) -> [String] {
        guard let directory = opendir(folder.path) else { return [] }
        defer { closedir(directory) }
        var names: [String] = []
        while let entry = readdir(directory) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self) }
            if name != ".", name != ".." { names.append(name) }
        }
        return names.sorted()
    }

    private static func size(of url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1)
    }
}
