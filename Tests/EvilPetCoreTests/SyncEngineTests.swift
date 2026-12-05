@testable import EvilPetCore
import Foundation
import os
import Testing

/// CLOUDY.WAV end to end on throwaway folders: scanning, reference warnings, applying with
/// backups, and every refusal (changed since preview, card gone, folder not empty).
struct SyncEngineTests {
    private let base: URL
    private let mac: URL
    private let card: URL
    private let backups: URL

    init() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("cloudy-\(UUID().uuidString)")
        mac = base.appendingPathComponent("mac")
        card = base.appendingPathComponent("card")
        backups = base.appendingPathComponent("backups")
        for folder in [mac, card] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    }

    private func put(_ text: String, _ path: String, in root: URL) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ path: String, in root: URL) -> String? {
        (try? Data(contentsOf: root.appendingPathComponent(path))).map { String(decoding: $0, as: UTF8.self) }
    }

    private func preset(wav: String) -> String { "{\n  \"file\": \"\(wav)\",\n  \"source\": \"line\"\n}" }

    private func preview(_ baseline: SyncBaseline = SyncBaseline()) throws -> SyncPlan {
        let plan = SyncPlanner.plan(baseline: baseline, mac: try SyncScanner.scan(mac, side: .mac, baseline: baseline),
                                    card: try SyncScanner.scan(card, side: .card, baseline: baseline))
        return SyncReferences.annotate(plan, read: SyncReferences.diskReader(mac: mac, card: card))
    }

    private func applier(available: Bool = true) -> SyncApplier {
        SyncApplier(mac: mac, card: card, backups: backups, isCardAvailable: { available })
    }

    /// Syncs once and returns the agreed baseline.
    private func settle() throws -> SyncBaseline {
        let plan = try preview()
        _ = applier().apply(plan.actions, from: plan)
        return SyncBaseline().updated(mac: try SyncScanner.scan(mac, side: .mac), card: try SyncScanner.scan(card, side: .card), at: Date())
    }

    @Test func scannerSyncsOnlyWAVsPresetsAndFolders() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        for path in ["LUNA.EVL", "LUNA.WAV", "low.wav", "SYNTHS/CLOUDS.EVL", "LUNA.EVL.bak", "evilpet0p63.fw",
                     "._LUNA.WAV", ".fseventsd/x", "notes.txt", ".DS_Store"] {
            try put("x", path, in: card)
        }
        let listing = try SyncScanner.scan(card, side: .card)
        #expect(listing.values.map(\.path).sorted() == ["LUNA.EVL", "LUNA.WAV", "SYNTHS", "SYNTHS/CLOUDS.EVL", "low.wav"])
        #expect(listing["luna.wav"]?.hash == "2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881")
    }

    @Test func unchangedFilesReuseTheRecordedHash() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put("abc", "A.WAV", in: mac)
        let scanned = try SyncScanner.scan(mac, side: .mac)
        var baseline = SyncBaseline().updated(mac: scanned, card: scanned, at: Date())
        baseline.records["a.wav"]?.hash = "recorded"
        #expect(try SyncScanner.scan(mac, side: .mac, baseline: baseline)["a.wav"]?.hash == "recorded")
        try put("abd", "A.WAV", in: mac)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: mac.appendingPathComponent("A.WAV").path)
        #expect(try SyncScanner.scan(mac, side: .mac, baseline: baseline)["a.wav"]?.hash != "recorded")
    }

    @Test func firstSyncMirrorsBothWaysAndKeepsPresetsByteForByte() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put(preset(wav: "CLOUDS.WAV"), "SYNTHS/CLOUDS.EVL", in: card)
        try put("clouds", "SYNTHS/CLOUDS.WAV", in: card)
        try put("kick", "KICK.WAV", in: mac)
        let plan = try preview()
        let report = applier().apply(plan.actions, from: plan)
        #expect(report.succeeded)
        #expect(read("SYNTHS/CLOUDS.EVL", in: mac) == preset(wav: "CLOUDS.WAV"))
        #expect(read("KICK.WAV", in: card) == "kick")
        #expect(try preview().isInSync)
    }

    @Test func replaceAndDeleteAreBackedUpFirst() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put("v1", "A.WAV", in: mac)
        try put("keep me", "B.WAV", in: mac)
        let baseline = try settle()
        try put("v2 from mac", "A.WAV", in: mac)
        try FileManager.default.removeItem(at: mac.appendingPathComponent("B.WAV"))
        let plan = try preview(baseline)
        #expect(plan.actions.map(\.operation) == [.replace("A.WAV"), .delete("B.WAV")])
        let report = applier().apply(plan.actions, from: plan)
        #expect(report.succeeded)
        #expect(read("A.WAV", in: card) == "v2 from mac")
        #expect(read("B.WAV", in: card) == nil)
        let run = try #require(report.backupFolder)
        #expect(read("card/A.WAV", in: run) == "v1")
        #expect(read("card/B.WAV", in: run) == "keep me")
        #expect(FileManager.default.fileExists(atPath: run.appendingPathComponent("journal.json").path))
        #expect(CardFileService.rawNames(in: card) == ["A.WAV"])
    }

    @Test func fileChangedAfterPreviewIsSkippedNotOverwritten() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put("v1", "A.WAV", in: mac)
        let baseline = try settle()
        try put("v2", "A.WAV", in: mac)
        let plan = try preview(baseline)
        try put("edited on card meanwhile", "A.WAV", in: card)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 120)], ofItemAtPath: card.appendingPathComponent("A.WAV").path)
        let report = applier().apply(plan.actions, from: plan)
        #expect(report.skipped.count == 1)
        #expect(read("A.WAV", in: card) == "edited on card meanwhile")
    }

    @Test func unavailableCardStopsBeforeAnyWrite() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put("kick", "KICK.WAV", in: mac)
        let plan = try preview()
        let report = applier(available: false).apply(plan.actions, from: plan)
        #expect(report.stopped != nil)
        #expect(report.outcomes.isEmpty)
        #expect(CardFileService.rawNames(in: card).isEmpty)
    }

    @Test func cardLostMidRunStopsAfterTheCurrentFile() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        for name in ["A.WAV", "B.WAV", "C.WAV"] { try put(name, name, in: mac) }
        let plan = try preview()
        let checks = OSAllocatedUnfairLock(initialState: 0)
        let flaky = SyncApplier(mac: mac, card: card, backups: backups) { checks.withLock { $0 += 1; return $0 <= 1 } }
        let report = flaky.apply(plan.actions, from: plan)
        #expect(report.applied.map(\.action.operation) == [.copy("A.WAV")])
        #expect(report.stopped != nil)
        #expect(!report.succeeded)
        #expect(CardFileService.rawNames(in: card) == ["A.WAV"])
    }

    @Test func renameIsAppliedAndFolderWithLeftoversIsKept() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put("clouds", "SYNTHS/CLOUDS.WAV", in: mac)
        let baseline = try settle()
        try FileManager.default.createDirectory(at: card.appendingPathComponent("PADS"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: card.appendingPathComponent("SYNTHS/CLOUDS.WAV"), to: card.appendingPathComponent("PADS/CLOUDS.WAV"))
        try FileManager.default.removeItem(at: card.appendingPathComponent("SYNTHS"))
        try put("not synced", "SYNTHS/readme.txt", in: mac)
        let plan = try preview(baseline)
        let report = applier().apply(plan.actions, from: plan)
        #expect(read("PADS/CLOUDS.WAV", in: mac) == "clouds")
        #expect(report.skipped.map(\.action.operation) == [.deleteFolder("SYNTHS")])
        #expect(read("SYNTHS/readme.txt", in: mac) == "not synced")
    }

    @Test func referenceWarningsFlagOrphanedPresetsButNotLiveOnes() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put(preset(wav: "LUNA.WAV"), "LUNA.EVL", in: mac)
        try put("luna", "LUNA.WAV", in: mac)
        try put(preset(wav: "RADIO.WAV"), "RADIO.EVL", in: mac)
        let baseline = try settle()
        try FileManager.default.removeItem(at: card.appendingPathComponent("LUNA.WAV"))
        try put(preset(wav: "PIPPIN.WAV"), "PIPPIN.EVL", in: mac)
        try put("pippin", "PIPPIN.WAV", in: mac)
        let plan = try preview(baseline)
        #expect(plan.warnings.map(\.path) == ["LUNA.EVL"])
        let onlyPreset = plan.actions.filter { $0.operation == .copy("PIPPIN.EVL") }
        var partial = plan
        partial.actions = onlyPreset
        #expect(SyncReferences.annotate(partial, read: SyncReferences.diskReader(mac: mac, card: card)).warnings.map(\.path) == ["PIPPIN.EVL"])
    }

    @Test func storeRoundTripsWithExactDates() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try put("abc", "A.WAV", in: mac)
        let scanned = try SyncScanner.scan(mac, side: .mac)
        let baseline = SyncBaseline().updated(mac: scanned, card: scanned, at: Date())
        let store = SyncStore(folder: base.appendingPathComponent("store"))
        try store.save(baseline, card: "098CA965-7E50")
        #expect(try store.load(card: "098CA965-7E50") == baseline)
        #expect(try store.load(card: "other").isFirstSync)
    }
}
