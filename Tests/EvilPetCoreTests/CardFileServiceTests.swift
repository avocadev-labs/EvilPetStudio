@testable import EvilPetCore
import Foundation
import Testing

/// Safe writes to the card: no overwrite, no sidecar metadata, native conversion.
struct CardFileServiceTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("evilpet-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func names() throws -> [String] { CardFileService.rawNames(in: folder) }

    @Test func copyNeverReplacesAndLeavesNoStagingFiles() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("src.wav")
        try WAVEncoder.pcm24Mono([0.1, 0.2]).write(to: source)
        try Data("keep".utf8).write(to: folder.appendingPathComponent("KICK.WAV"))
        #expect(throws: CardFileService.Failure.exists("KICK.WAV")) { try CardFileService.copy(source, into: folder, as: "KICK.WAV") }
        #expect(try Data(contentsOf: folder.appendingPathComponent("KICK.WAV")) == Data("keep".utf8))
        _ = try CardFileService.copy(source, into: folder, as: "KICK_2.WAV")
        #expect(try names() == ["KICK.WAV", "KICK_2.WAV", "src.wav"])
    }

    @Test func copyCarriesDataButNotExtendedAttributes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("tagged.wav")
        try Data("audio".utf8).write(to: source)
        #expect(setxattr(source.path, "com.apple.metadata:test", "x", 1, 0, 0) == 0)
        let copy = try CardFileService.copy(source, into: folder, as: "COPY.WAV")
        // macOS may stamp its own com.apple.provenance on any new file; the source's attributes must not follow.
        var names = [CChar](repeating: 0, count: 1024)
        let length = listxattr(copy.path, &names, names.count, 0)
        #expect(!String(decoding: names.prefix(max(length, 0)).map { UInt8(bitPattern: $0) }, as: UTF8.self).contains("com.apple.metadata"))
        #expect(try Data(contentsOf: copy) == Data("audio".utf8))
    }

    @Test func caseOnlyRenameWorks() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("pad.wav")
        try Data("x".utf8).write(to: file)
        _ = try CardFileService.rename(file, to: "PAD.WAV")
        #expect(try names() == ["PAD.WAV"])
    }

    @Test func renameRefusesAnExistingName() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("a".utf8).write(to: folder.appendingPathComponent("A.WAV"))
        try Data("b".utf8).write(to: folder.appendingPathComponent("B.WAV"))
        #expect(throws: CardFileService.Failure.exists("B.WAV")) { try CardFileService.rename(folder.appendingPathComponent("A.WAV"), to: "B.WAV") }
    }

    @Test func convertsStereo441To48kMono24AndKeepsTheOriginal() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // 0.5 s of 16-bit 44.1 kHz stereo: L = +0.5, R = -0.25 → mono average +0.125.
        var source = Data("RIFF".utf8); source.appendLE(UInt32(36 + 88_200)); source.append(contentsOf: Array("WAVEfmt ".utf8))
        source.appendLE(UInt32(16)); source.appendLE(UInt16(1)); source.appendLE(UInt16(2)); source.appendLE(UInt32(44_100))
        source.appendLE(UInt32(176_400)); source.appendLE(UInt16(4)); source.appendLE(UInt16(16))
        source.append(contentsOf: Array("data".utf8)); source.appendLE(UInt32(88_200))
        for _ in 0..<22_050 { source.appendLE(Int16(16_384)); source.appendLE(Int16(-8_192)) }
        let url = folder.appendingPathComponent("STEREO.WAV")
        try source.write(to: url)

        let converted = try CardFileService.convertToNative(url)
        let info = try WAVInfo.parse(converted)
        #expect(EvilPetCompatibility.check(info).level == .native)
        #expect(abs(info.duration - 0.5) < 0.01)
        let middle = 44 + Int(info.frameCount / 2) * 3
        let raw = Int32(converted[middle]) | Int32(converted[middle + 1]) << 8 | Int32(Int8(bitPattern: converted[middle + 2])) << 16
        #expect(abs(Double(raw) / 8_388_607 - 0.125) < 0.01)
        #expect(try Data(contentsOf: url) == source)
    }

    @Test func peaksFollowTheAudio() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("P.WAV")
        try WAVEncoder.pcm24Mono([Float](repeating: 0.8, count: 4_800) + [Float](repeating: 0, count: 4_800)).write(to: url)
        let peaks = try CardFileService.peaks(of: url, columns: 4)
        #expect(peaks.count == 4)
        #expect(abs(peaks[0] - 0.8) < 0.001)
        #expect(peaks[3] == 0)
    }

    @Test func onlyRealAppleDoubleSidecarsAreRemoved() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("A.WAV"), other = folder.appendingPathComponent("B.WAV")
        try Data("a".utf8).write(to: wav)
        try Data("b".utf8).write(to: other)
        try Data([0x00, 0x05, 0x16, 0x07, 0, 2]).write(to: folder.appendingPathComponent("._A.WAV"))
        try Data("not appledouble".utf8).write(to: folder.appendingPathComponent("._B.WAV"))
        #expect(CardFileService.sidecars(under: folder).map(\.lastPathComponent) == ["._A.WAV"])
        CardFileService.removeSidecar(of: wav)
        CardFileService.removeSidecar(of: other)
        #expect(try names() == ["._B.WAV", "A.WAV", "B.WAV"])
    }
}
