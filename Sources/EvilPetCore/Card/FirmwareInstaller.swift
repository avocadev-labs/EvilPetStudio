import Foundation

/// Puts a checked firmware update in the card root, where the PET looks for it. Older update files
/// in the root are moved into `OLD FIRMWARE` first (never deleted), so the PET only ever sees one.
/// Runs off the main thread.
public enum FirmwareInstaller {
    /// Folder in the card root that keeps the update files a newer drop replaced.
    public static let archiveFolder = "OLD FIRMWARE"

    public struct Outcome: Equatable, Sendable {
        /// Name of the update file now in the card root.
        public let installed: String
        public let version: String
        /// Older update files moved into `archiveFolder`, by their name there.
        public let archived: [String]
        /// The same file was already in the root: nothing was copied or moved.
        public let alreadyOnCard: Bool
    }

    /// Checks `source` and installs it in the card root.
    /// - Parameters:
    ///   - source: the dropped `.fw` file (only read); it lands under its official `evilpetXpYY.fw` name.
    ///   - root: the mounted card.
    /// - Returns: what was installed and what was moved aside.
    public static func install(_ source: URL, onCard root: URL) throws -> Outcome {
        let data = try Data(contentsOf: source)
        let image = try FirmwareImage.validate(data, name: source.lastPathComponent)
        // validate succeeded, so the name carries a version.
        let name = FirmwareImage.canonicalName(for: source.lastPathComponent) ?? source.lastPathComponent
        let current = CardFileService.rawNames(in: root).filter(FirmwareImage.isUpdateFile)
        if let same = current.first(where: { CardNaming.same($0, name) }),
           (try? Data(contentsOf: root.appendingPathComponent(same))) == data {
            return Outcome(installed: same, version: image.version, archived: [], alreadyOnCard: true)
        }
        let moved = try archive(current, in: root)
        do {
            _ = try CardFileService.copy(source, into: root, as: name)
        } catch {
            restore(moved, in: root)
            throw error
        }
        return Outcome(installed: name, version: image.version, archived: moved.map(\.archivedName), alreadyOnCard: false)
    }

    private struct Move {
        let originalName: String
        let archivedName: String
    }

    /// Moves `names` from the root into the archive folder, renaming on a clash there.
    private static func archive(_ names: [String], in root: URL) throws -> [Move] {
        guard !names.isEmpty else { return [] }
        let folder = root.appendingPathComponent(archiveFolder, isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            _ = try CardFileService.makeFolder(archiveFolder, in: root)
        }
        var moves: [Move] = []
        for name in names {
            let source = root.appendingPathComponent(name)
            let target = CardNaming.unique(name, among: CardFileService.rawNames(in: folder))
            CardFileService.removeSidecar(of: source)
            do {
                try FileManager.default.moveItem(at: source, to: folder.appendingPathComponent(target))
            } catch {
                restore(moves, in: root)
                throw error
            }
            CardFileService.removeSidecar(of: folder.appendingPathComponent(target))
            moves.append(Move(originalName: name, archivedName: target))
        }
        return moves
    }

    /// Best-effort undo of `archive`, so a failed install leaves the root as it was.
    private static func restore(_ moves: [Move], in root: URL) {
        let folder = root.appendingPathComponent(archiveFolder, isDirectory: true)
        for move in moves {
            try? FileManager.default.moveItem(at: folder.appendingPathComponent(move.archivedName),
                                              to: root.appendingPathComponent(move.originalName))
        }
    }
}
