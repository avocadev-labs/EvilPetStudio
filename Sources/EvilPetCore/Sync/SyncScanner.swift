import CryptoKit
import Foundation

/// Lists what CLOUDY.WAV syncs under a root: folders, `.wav` and `.evl` files. Everything else
/// stays put — `._` sidecars, `.fseventsd`, `.EVL.bak` (the PET's own overwrite backups),
/// firmware `.fw` files. Only reads.
public enum SyncScanner {
    /// Whether `name` takes part in sync.
    public static func isSynced(_ name: String, isDirectory: Bool) -> Bool {
        guard !CardNaming.isSystemJunk(name) else { return false }
        switch CardNaming.kind(of: name, isDirectory: isDirectory) {
        case .folder, .preset, .wav: return true
        case .presetBackup, .other: return false
        }
    }

    /// - Parameters:
    ///   - root: the mirror folder or the card's volume.
    ///   - side: which side `root` is, to reuse that side's recorded dates.
    ///   - baseline: the last agreed state. A file whose size and date match its record takes the
    ///     recorded hash; every other file is hashed.
    /// - Returns: the listing, keyed by `SyncKey`.
    public static func scan(_ root: URL, side: SyncSide, baseline: SyncBaseline = SyncBaseline()) throws -> SyncListing {
        var listing: SyncListing = [:]
        try walk(root, relative: "", side: side, baseline: baseline, into: &listing)
        return listing
    }

    private static func walk(_ folder: URL, relative: String, side: SyncSide, baseline: SyncBaseline,
                             into listing: inout SyncListing) throws {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let children = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)
        for url in children {
            let values = try url.resourceValues(forKeys: Set(keys))
            let isFolder = values.isDirectory ?? false
            let name = url.lastPathComponent
            guard isSynced(name, isDirectory: isFolder) else { continue }
            let path = relative.isEmpty ? name : "\(relative)/\(name)"
            var item = SyncItem(path: path, isFolder: isFolder, size: Int64(values.fileSize ?? 0),
                                modified: values.contentModificationDate ?? .distantPast)
            if isFolder {
                item.size = 0
                listing[SyncKey.of(path)] = item
                try walk(url, relative: path, side: side, baseline: baseline, into: &listing)
            } else {
                item.hash = try knownHash(of: item, side: side, baseline: baseline) ?? hash(url)
                listing[SyncKey.of(path)] = item
            }
        }
    }

    /// The recorded hash when size and date still match the baseline (the metadata fast path).
    static func knownHash(of item: SyncItem, side: SyncSide, baseline: SyncBaseline) -> String? {
        guard let record = baseline.records[SyncKey.of(item.path)], !record.isFolder,
              record.size == item.size, let recorded = record.modified(on: side),
              abs(recorded.timeIntervalSince(item.modified)) < 0.001 else { return nil }
        return record.hash
    }

    /// SHA-256 of a file, read in 1 MB blocks.
    public static func hash(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let block = try handle.read(upToCount: 1 << 20), !block.isEmpty { hasher.update(data: block) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
