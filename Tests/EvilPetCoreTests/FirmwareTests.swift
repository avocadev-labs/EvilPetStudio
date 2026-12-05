@testable import EvilPetCore
import Foundation
import Testing

/// Firmware drops: the PET's own header checks, and the card root ending with exactly one update file.
struct FirmwareTests {
    private let card: URL
    private let mac: URL

    init() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("evilpet-fw-\(UUID().uuidString)")
        card = base.appendingPathComponent("card")
        mac = base.appendingPathComponent("mac")
        try FileManager.default.createDirectory(at: card, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
    }

    private func cleanUp() { try? FileManager.default.removeItem(at: card.deletingLastPathComponent()) }

    /// A valid STM2 file: 512-byte header with the image length and byte-sum, then `payload`.
    private func image(_ payload: [UInt8]) -> Data {
        var header = [UInt8](repeating: 0, count: FirmwareImage.headerSize)
        header.replaceSubrange(0..<4, with: Array("STM2".utf8))
        let sum = payload.reduce(UInt32(0)) { $0 &+ UInt32($1) }
        for (offset, value) in [(0x44, sum), (0x4C, UInt32(payload.count))] {
            for byte in 0..<4 { header[offset + byte] = UInt8(truncatingIfNeeded: value >> (8 * UInt32(byte))) }
        }
        return Data(header + payload)
    }

    private func dropped(_ name: String, _ data: Data) throws -> URL {
        let url = mac.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    @Test func versionComesFromTheName() {
        #expect(FirmwareImage.version(fromName: "evilpet1p72.fw") == "1.72")
        #expect(FirmwareImage.version(fromName: "EVILPET1P63.FW") == "1.63")
        #expect(FirmwareImage.version(fromName: "evilpet.fw") == nil)
        #expect(FirmwareImage.canonicalName(for: "_evilpet1p72.fw") == "evilpet1p72.fw")
        #expect(FirmwareImage.canonicalName(for: "EvilPet1p72 (1).FW") == "evilpet1p72.fw")
        #expect(FirmwareImage.canonicalName(for: "update.fw") == nil)
        #expect(!FirmwareImage.isUpdateFile("._evilpet1p63.fw"))
        #expect(!FirmwareImage.isUpdateFile("evilpet1p63.wav"))
        #expect(FirmwareImage.isUpdateFile("update.fw"), "a .fw without a version still gets an error, not silence")
    }

    @Test func validImagePasses() throws {
        let checked = try FirmwareImage.validate(image([1, 2, 250, 255]), name: "evilpet1p72.fw")
        #expect(checked == FirmwareImage(version: "1.72", imageLength: 4))
    }

    @Test func damagedImagesAreRefused() {
        var corrupt = image([1, 2, 3])
        corrupt[corrupt.count - 1] ^= 0xFF
        #expect(throws: FirmwareImage.Failure.checksumMismatch) { try FirmwareImage.validate(corrupt, name: "evilpet1p72.fw") }
        let truncated = image([1, 2, 3]).dropLast()
        #expect(throws: FirmwareImage.Failure.lengthMismatch(header: 3, actual: 2)) {
            try FirmwareImage.validate(Data(truncated), name: "evilpet1p72.fw")
        }
        var noMagic = image([1])
        noMagic[0] = 0
        #expect(throws: FirmwareImage.Failure.badMagic) { try FirmwareImage.validate(noMagic, name: "evilpet1p72.fw") }
        #expect(throws: FirmwareImage.Failure.tooShort) { try FirmwareImage.validate(Data([0x53]), name: "evilpet1p72.fw") }
        #expect(throws: FirmwareImage.Failure.notFirmwareName("update.fw")) { try FirmwareImage.validate(image([1]), name: "update.fw") }
    }

    @Test func olderUpdateIsMovedAsideAndNewOneLandsInTheRoot() throws {
        defer { cleanUp() }
        try image([9]).write(to: card.appendingPathComponent("evilpet1p63.fw"))
        try Data("kick".utf8).write(to: card.appendingPathComponent("KICK.WAV"))
        let outcome = try FirmwareInstaller.install(try dropped("evilpet1p72.fw", image([1, 2])), onCard: card)
        #expect(outcome == FirmwareInstaller.Outcome(installed: "evilpet1p72.fw", version: "1.72",
                                                     archived: ["evilpet1p63.fw"], alreadyOnCard: false))
        #expect(CardFileService.rawNames(in: card) == ["KICK.WAV", "OLD FIRMWARE", "evilpet1p72.fw"])
        let archive = card.appendingPathComponent(FirmwareInstaller.archiveFolder)
        #expect(CardFileService.rawNames(in: archive) == ["evilpet1p63.fw"])
        #expect(try Data(contentsOf: card.appendingPathComponent("evilpet1p72.fw")) == image([1, 2]))
    }

    @Test func archiveClashGetsANewName() throws {
        defer { cleanUp() }
        let archive = card.appendingPathComponent(FirmwareInstaller.archiveFolder)
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: false)
        try image([7]).write(to: archive.appendingPathComponent("evilpet1p63.fw"))
        try image([8]).write(to: card.appendingPathComponent("evilpet1p63.fw"))
        let outcome = try FirmwareInstaller.install(try dropped("evilpet1p63.fw", image([5])), onCard: card)
        #expect(outcome.archived == ["evilpet1p63_2.fw"])
        #expect(try Data(contentsOf: archive.appendingPathComponent("evilpet1p63.fw")) == image([7]), "older archive kept")
        #expect(try Data(contentsOf: card.appendingPathComponent("evilpet1p63.fw")) == image([5]))
    }

    @Test func renamedUpdateLandsUnderItsOfficialName() throws {
        defer { cleanUp() }
        try image([9]).write(to: card.appendingPathComponent("_evilpet1p63.fw"))
        let outcome = try FirmwareInstaller.install(try dropped("_evilpet1p72.fw", image([4])), onCard: card)
        #expect(outcome.installed == "evilpet1p72.fw" && outcome.archived == ["_evilpet1p63.fw"])
        #expect(CardFileService.rawNames(in: card) == ["OLD FIRMWARE", "evilpet1p72.fw"])
    }

    @Test func sameFileAgainChangesNothing() throws {
        defer { cleanUp() }
        try image([3]).write(to: card.appendingPathComponent("evilpet1p72.fw"))
        let outcome = try FirmwareInstaller.install(try dropped("evilpet1p72.fw", image([3])), onCard: card)
        #expect(outcome.alreadyOnCard)
        #expect(CardFileService.rawNames(in: card) == ["evilpet1p72.fw"])
    }

    @Test func invalidFileLeavesTheCardUntouched() throws {
        defer { cleanUp() }
        try image([9]).write(to: card.appendingPathComponent("evilpet1p63.fw"))
        var bad = image([1, 2])
        bad[bad.count - 1] = 0
        #expect(throws: FirmwareImage.Failure.checksumMismatch) {
            try FirmwareInstaller.install(try dropped("evilpet1p72.fw", bad), onCard: card)
        }
        #expect(CardFileService.rawNames(in: card) == ["evilpet1p63.fw"])
    }

    @Test func realFirmwareFilesPass() throws {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Evil_update")
        let files = CardFileService.rawNames(in: folder).filter(FirmwareImage.isUpdateFile)
        for name in files {
            let data = try Data(contentsOf: folder.appendingPathComponent(name))
            #expect(throws: Never.self) { try FirmwareImage.validate(data, name: name) }
        }
    }
}
