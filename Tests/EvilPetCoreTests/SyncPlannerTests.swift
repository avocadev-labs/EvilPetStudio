@testable import EvilPetCore
import Foundation
import Testing

/// CLOUDY.WAV planning rules, in memory: what is carried over, what is a conflict, what is never
/// deleted.
struct SyncPlannerTests {
    private func file(_ path: String, _ hash: String) -> SyncItem {
        SyncItem(path: path, isFolder: false, size: Int64(hash.count), modified: Date(timeIntervalSince1970: 1), hash: hash)
    }

    private func folder(_ path: String) -> SyncItem { SyncItem(path: path, isFolder: true) }

    private func listing(_ items: SyncItem...) -> SyncListing {
        Dictionary(uniqueKeysWithValues: items.map { (SyncKey.of($0.path), $0) })
    }

    /// The baseline both sides agreed on, made from `items`.
    private func agreed(_ items: SyncItem...) -> SyncBaseline {
        let both = Dictionary(uniqueKeysWithValues: items.map { (SyncKey.of($0.path), $0) })
        return SyncBaseline().updated(mac: both, card: both, at: Date(timeIntervalSince1970: 10))
    }

    private func operations(_ plan: SyncPlan) -> [String] {
        plan.actions.map { "\($0.target.rawValue) \($0.operation)" }
    }

    @Test func firstSyncCopiesOneSidedFilesAndNeverDeletes() {
        let mac = listing(file("LUNA.WAV", "a"), file("ONLY_MAC.EVL", "m"), file("BOTH.WAV", "x"))
        let card = listing(file("luna.wav", "a"), file("ONLY_CARD.WAV", "c"), file("BOTH.WAV", "y"))
        let plan = SyncPlanner.plan(baseline: SyncBaseline(), mac: mac, card: card)
        #expect(operations(plan) == ["mac copy(\"ONLY_CARD.WAV\")", "card copy(\"ONLY_MAC.EVL\")"])
        #expect(plan.conflicts.map(\.path) == ["BOTH.WAV"])
        #expect(plan.actions.allSatisfy { !$0.needsConfirmation })
    }

    @Test func oneSidedChangesAreCarriedOver() {
        let baseline = agreed(file("A.WAV", "a"), file("B.WAV", "b"), file("C.EVL", "c"))
        let mac = listing(file("A.WAV", "a2"), file("B.WAV", "b"), file("C.EVL", "c"), file("NEW.WAV", "n"))
        let card = listing(file("A.WAV", "a"), file("C.EVL", "c"))
        let plan = SyncPlanner.plan(baseline: baseline, mac: mac, card: card)
        #expect(operations(plan) == ["card copy(\"NEW.WAV\")", "card replace(\"A.WAV\")", "mac delete(\"B.WAV\")"])
        #expect(plan.conflicts.isEmpty)
        #expect(plan.actions.filter(\.needsConfirmation).map(\.operation) == [.replace("A.WAV"), .delete("B.WAV")])
    }

    @Test func sameChangeOnBothSidesNeedsNothing() {
        let baseline = agreed(file("A.WAV", "a"), file("GONE.WAV", "g"))
        let both = listing(file("A.WAV", "a2"))
        #expect(SyncPlanner.plan(baseline: baseline, mac: both, card: both).isInSync)
    }

    @Test func differentChangesOnBothSidesConflict() {
        let baseline = agreed(file("A.WAV", "a"), file("B.WAV", "b"))
        let mac = listing(file("A.WAV", "mac"), file("B.WAV", "b2"))
        let card = listing(file("A.WAV", "card"))
        let plan = SyncPlanner.plan(baseline: baseline, mac: mac, card: card)
        #expect(plan.actions.isEmpty)
        #expect(plan.conflicts.map(\.path) == ["A.WAV", "B.WAV"])
        #expect(plan.conflicts[1].macChange == .modified)
        #expect(plan.conflicts[1].cardChange == .deleted)
    }

    @Test func renameIsCarriedAsRename() {
        let baseline = agreed(file("LUNA.WAV", "a"), file("LUNA.EVL", "e"))
        let mac = listing(file("LUNA.WAV", "a"), file("LUNA.EVL", "e"))
        let card = listing(file("MOON.WAV", "a"), file("LUNA.EVL", "e"))
        let plan = SyncPlanner.plan(baseline: baseline, mac: mac, card: card)
        #expect(operations(plan) == ["mac rename(from: \"LUNA.WAV\", to: \"MOON.WAV\")"])
    }

    @Test func caseOnlyRenameIsARename() {
        let baseline = agreed(file("luna.wav", "a"))
        let plan = SyncPlanner.plan(baseline: baseline, mac: listing(file("luna.wav", "a")), card: listing(file("LUNA.WAV", "a")))
        // Same key on case-insensitive file systems: the content is identical, so nothing to do.
        #expect(plan.isInSync)
    }

    @Test func ambiguousDuplicatesAreNotGuessedAsRenames() {
        let baseline = agreed(file("A.WAV", "same"))
        let mac = listing(file("A.WAV", "same"))
        let card = listing(file("B.WAV", "same"), file("C.WAV", "same"))
        let plan = SyncPlanner.plan(baseline: baseline, mac: mac, card: card)
        #expect(operations(plan) == ["mac copy(\"B.WAV\")", "mac copy(\"C.WAV\")", "mac delete(\"A.WAV\")"])
    }

    @Test func folderRenameMovesFilesThenRemovesTheOldFolder() {
        let baseline = agreed(folder("SYNTHS"), file("SYNTHS/CLOUDS.WAV", "c"))
        let mac = listing(folder("SYNTHS"), file("SYNTHS/CLOUDS.WAV", "c"))
        let card = listing(folder("PADS"), file("PADS/CLOUDS.WAV", "c"))
        let plan = SyncPlanner.plan(baseline: baseline, mac: mac, card: card)
        #expect(operations(plan) == [
            "mac makeFolder(\"PADS\")",
            "mac rename(from: \"SYNTHS/CLOUDS.WAV\", to: \"PADS/CLOUDS.WAV\")",
            "mac deleteFolder(\"SYNTHS\")",
        ])
    }

    @Test func fileAgainstFolderIsAConflict() {
        let plan = SyncPlanner.plan(baseline: SyncBaseline(), mac: listing(folder("KICK")), card: listing(file("KICK", "k")))
        #expect(plan.actions.isEmpty)
        #expect(plan.conflicts.first?.summary == "A file on one side is a folder on the other")
    }

    @Test func resolutionsBecomeActionsOnTheLosingSide() {
        let conflict = SyncConflict(path: "A.WAV", mac: file("A.WAV", "m"), card: file("A.WAV", "c"), macChange: .modified, cardChange: .modified)
        #expect(SyncPlanner.actions(resolving: conflict, with: .keepMac).map(\.operation) == [.replace("A.WAV")])
        #expect(SyncPlanner.actions(resolving: conflict, with: .keepCard).map(\.target) == [.mac])
        #expect(SyncPlanner.actions(resolving: conflict, with: .skip).isEmpty)
        let deletedOnCard = SyncConflict(path: "B.WAV", mac: file("B.WAV", "m"), card: nil, macChange: .modified, cardChange: .deleted)
        #expect(SyncPlanner.actions(resolving: deletedOnCard, with: .keepMac).map(\.operation) == [.copy("B.WAV")])
        #expect(SyncPlanner.actions(resolving: deletedOnCard, with: .keepCard).map(\.operation) == [.delete("B.WAV")])
    }

    @Test func baselineKeepsOldRecordsWhereSidesStillDisagree() {
        let baseline = agreed(file("A.WAV", "a"), file("B.WAV", "b"))
        let updated = baseline.updated(mac: listing(file("A.WAV", "a2"), file("B.WAV", "b2")),
                                       card: listing(file("A.WAV", "a2"), file("B.WAV", "b")), at: Date(timeIntervalSince1970: 20))
        #expect(updated.records["a.wav"]?.hash == "a2")
        #expect(updated.records["b.wav"]?.hash == "b")
        #expect(updated.lastSuccessfulSync == Date(timeIntervalSince1970: 20))
    }
}
