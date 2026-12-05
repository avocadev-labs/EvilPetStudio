@testable import EvilPetCore
import Foundation
import Testing

/// WAV parsing, EVIL PET compatibility, preset reading, naming and the card index.
struct CardFilesTests {
    /// A WAV header with `fmt ` and `data`, optionally preceded by a JUNK chunk.
    private func wav(tag: UInt16 = 1, channels: UInt16 = 1, rate: UInt32 = 48_000, bits: UInt16 = 24,
                     frames: Int = 48_000, junk: Bool = false) -> Data {
        let block = Int(channels) * Int(bits / 8)
        var data = Data("RIFF".utf8); data.appendLE(UInt32(0)); data.append(contentsOf: Array("WAVE".utf8))
        if junk { data.append(contentsOf: Array("JUNK".utf8)); data.appendLE(UInt32(5)); data.append(contentsOf: [0, 0, 0, 0, 0, 0]) }
        data.append(contentsOf: Array("fmt ".utf8)); data.appendLE(UInt32(16))
        data.appendLE(tag); data.appendLE(channels); data.appendLE(rate); data.appendLE(rate * UInt32(block))
        data.appendLE(UInt16(block)); data.appendLE(bits)
        data.append(contentsOf: Array("data".utf8)); data.appendLE(UInt32(frames * block))
        data.append(Data(count: frames * block))
        return data
    }

    @Test func parsesWAVAfterAJunkChunk() throws {
        let info = try WAVInfo.parse(wav(channels: 2, rate: 44_100, bits: 16, frames: 44_100, junk: true))
        #expect(info == WAVInfo(encoding: .pcm, channels: 2, sampleRate: 44_100, bitsPerSample: 16, dataBytes: 176_400))
        #expect(info.duration == 1)
    }

    @Test func rejectsNonWAV() {
        #expect(throws: WAVInfo.ParseError.notRIFFWave) { try WAVInfo.parse(Data("hello world!".utf8)) }
    }

    @Test func nativeFormatIsNative() throws {
        #expect(EvilPetCompatibility.check(try WAVInfo.parse(wav())).level == .native)
    }

    @Test func manualFormatsLoadWithNotes() throws {
        let stereo44 = EvilPetCompatibility.check(try WAVInfo.parse(wav(channels: 2, rate: 44_100, bits: 16)))
        #expect(stereo44.level == .loads)
        #expect(stereo44.notes.count == 3)  // resampled, summed to mono, 16-bit
        #expect(EvilPetCompatibility.check(try WAVInfo.parse(wav(rate: 96_000))).level == .loads)
    }

    @Test func formatsOutsideTheManualAreUnsupported() throws {
        #expect(EvilPetCompatibility.check(try WAVInfo.parse(wav(tag: 3, bits: 32))).level == .unsupported)
        #expect(EvilPetCompatibility.check(try WAVInfo.parse(wav(rate: 22_050))).level == .unsupported)
        #expect(EvilPetCompatibility.check(try WAVInfo.parse(wav(bits: 8, frames: 10))).level == .unsupported)
        #expect(EvilPetCompatibility.check(try WAVInfo.parse(wav(channels: 4, frames: 10))).level == .unsupported)
    }

    @Test func overTenMinutesIsFlagged() {
        let long = WAVInfo(encoding: .pcm, channels: 1, sampleRate: 48_000, bitsPerSample: 24, dataBytes: 48_000 * 3 * 601)
        #expect(EvilPetCompatibility.check(long).notes == ["Longer than the 10-minute buffer"])
    }

    @Test func encoderWritesNativeWAVThatRoundTrips() throws {
        let data = WAVEncoder.pcm24Mono([0, 1, -1, 0.5])
        #expect(data.count == 44 + 12)
        let info = try WAVInfo.parse(data)
        #expect(EvilPetCompatibility.check(info).level == .native)
        #expect(info.frameCount == 4)
        #expect(Array(data[47...49]) == [0xFF, 0xFF, 0x7F])  // +1.0 = 0x7FFFFF little-endian
    }

    @Test func monoMixAveragesAndPeaksAreAbsolute() {
        #expect(WAVEncoder.mixToMono([[1, 0], [0, -1]]) == [0.5, -0.5])
        #expect(WAVEncoder.peaks([0.1, -0.9, 0.2, 0.3], columns: 2) == [0.9, 0.3])
    }

    @Test func presetSummaryReadsFileModesAndLFOs() throws {
        let json = """
        {"file": "LUNA.WAV", "source": "line", "play_mode": "latched", "autostart": "play",
         "params": {"grain_size": 0.5, "mix": 1}, "lfos": {"selected_lfo": 1, "lfo1": {"mix": 0.3, "grain_size": 0, "clock": "internal"}},
         "pedal": {"points": [{}, {}]}}
        """
        let preset = try EVLPreset.parse(Data(json.utf8))
        #expect(preset.file == "LUNA.WAV")
        #expect(preset.modes.map(\.key) == ["source", "play_mode", "autostart"])
        #expect(preset.params.map(\.key) == ["grain_size", "mix"])
        #expect(preset.lfoAssignments == [1, 0, 0])
        #expect(preset.selectedLFO == 1)
        #expect(preset.pedalPoints == 2)
    }

    @Test func namingIsFATSafeAndNeverCollides() {
        #expect(CardNaming.sanitize("kick: 1/2?. ") == "kick_ 1_2_")
        #expect(CardNaming.unique("KICK.wav", among: ["kick.WAV", "KICK_2.wav"]) == "KICK_3.wav")
        #expect(CardNaming.unique("SNARE.wav", among: ["kick.wav"]) == "SNARE.wav")
        #expect(CardNaming.convertedName(for: "Pad.WAV") == "Pad_48K.wav")
        #expect(CardNaming.convertedName(for: "Pad_48k.wav") == "Pad_48k.wav")
        #expect(CardNaming.kind(of: "A.EVL.bak", isDirectory: false) == .presetBackup)
        #expect(CardNaming.isSystemJunk("._KICK.WAV"))
    }

    private func preset(_ path: String, file: String?) -> CardEntry {
        CardEntry(path: path, kind: .preset, preset: EVLPreset(file: file, source: nil, modes: [], params: [], selectedLFO: nil,
                                                               lfoAssignments: [0, 0, 0], pedalPoints: 0, keyCount: 1))
    }

    @Test func presetReferencesResolveInTheSameFolderIgnoringCase() {
        let wav = CardEntry(path: "PADS/luna.wav", kind: .wav)
        let index = CardIndex(entries: [CardEntry(path: "PADS", kind: .folder), wav, preset("PADS/LUNA.EVL", file: "LUNA.WAV"),
                                        preset("OTHER.EVL", file: "LUNA.WAV"), preset("LIVE.EVL", file: nil)])
        #expect(index.reference(of: index.entry("pads/luna.evl")!) == .resolved(wav))
        #expect(index.reference(of: index.entry("OTHER.EVL")!) == .missing("LUNA.WAV"))
        #expect(index.reference(of: index.entry("LIVE.EVL")!) == PresetReference.none)
        #expect(index.presets(using: wav).map(\.name) == ["LUNA.EVL"])
    }

    @Test func renamingPresetsOrUsedWAVsNeedsConfirmation() {
        let used = CardEntry(path: "A.WAV", kind: .wav), loose = CardEntry(path: "B.WAV", kind: .wav)
        let index = CardIndex(entries: [used, loose, preset("A.EVL", file: "A.WAV")])
        #expect(index.confirmationReason(renamingOrMoving: index.entry("A.EVL")!) != nil)
        #expect(index.confirmationReason(renamingOrMoving: used) != nil)
        #expect(index.confirmationReason(renamingOrMoving: loose) == nil)
    }

    @Test func searchAndSortKeepFoldersFirst() {
        let index = CardIndex(entries: [CardEntry(path: "b kick.wav", kind: .wav, size: 1), CardEntry(path: "Kicks", kind: .folder),
                                        CardEntry(path: "a snare.wav", kind: .wav, size: 9), CardEntry(path: "Kicks/Kick Deep.wav", kind: .wav, size: 5)])
        #expect(index.search("kick").map(\.path) == ["b kick.wav", "Kicks", "Kicks/Kick Deep.wav"])
        #expect(index.search("KICK deep").map(\.path) == ["Kicks/Kick Deep.wav"])
        #expect(CardIndex.sorted(index.children(of: ""), by: .size, ascending: false).map(\.name) == ["Kicks", "a snare.wav", "b kick.wav"])
    }

    @Test func scanReadsHeadersAndSkipsMacJunk() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("evilpet-scan-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("SUB"), withIntermediateDirectories: true)
        try wav().write(to: root.appendingPathComponent("SUB/PAD.WAV"))
        try Data("{\"file\":\"PAD.WAV\"}".utf8).write(to: root.appendingPathComponent("SUB/PAD.EVL"))
        try Data("x".utf8).write(to: root.appendingPathComponent("SUB/._PAD.WAV"))
        try Data("x".utf8).write(to: root.appendingPathComponent("BROKEN.EVL"))
        let index = CardIndex.scan(root)
        #expect(Set(index.entries.map(\.path)) == ["SUB", "SUB/PAD.WAV", "SUB/PAD.EVL", "BROKEN.EVL"])
        #expect(index.entry("SUB/PAD.WAV")?.wav?.sampleRate == 48_000)
        #expect(index.entry("BROKEN.EVL")?.readError != nil)
        if case .resolved = index.reference(of: index.entry("SUB/PAD.EVL")!) {} else { Issue.record("PAD.EVL should resolve") }
    }
}
