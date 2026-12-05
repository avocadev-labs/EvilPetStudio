import Foundation

extension SyncBaseline {
    /// The baseline after a sync. An item both sides now agree on is recorded afresh; an item
    /// they still disagree on (skipped, declined or failed) keeps its old record, so the same
    /// change is proposed again next time instead of being forgotten.
    /// - Parameters:
    ///   - mac: the mirror after the sync.
    ///   - card: the card after the sync.
    ///   - date: when the sync succeeded.
    /// - Returns: the new baseline.
    public func updated(mac: SyncListing, card: SyncListing, at date: Date) -> SyncBaseline {
        var records: [String: SyncRecord] = [:]
        for key in Set(mac.keys).union(card.keys) {
            if let macItem = mac[key], let cardItem = card[key], macItem.sameContent(as: cardItem) {
                records[key] = SyncRecord(path: macItem.path, isFolder: macItem.isFolder, size: macItem.size,
                                          hash: macItem.hash, macModified: macItem.modified, cardModified: cardItem.modified)
            } else if let previous = self.records[key] {
                records[key] = previous
            }
        }
        return SyncBaseline(records: records, lastSuccessfulSync: date)
    }
}

/// Saves one baseline per card (by volume UUID) as JSON. Writes go to a temporary file first and
/// replace the old one atomically.
public struct SyncStore: Sendable {
    public let folder: URL

    /// - Parameter folder: where baselines live (created on first save).
    public init(folder: URL) { self.folder = folder }

    /// `~/Library/Application Support/EVIL PET Studio/CardSync`.
    public static var standard: SyncStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return SyncStore(folder: support.appendingPathComponent("EVIL PET Studio/CardSync", isDirectory: true))
    }

    /// - Parameter card: the card's volume UUID.
    /// - Returns: the saved baseline, or an empty one before the first sync.
    public func load(card: String) throws -> SyncBaseline {
        let url = file(for: card)
        guard FileManager.default.fileExists(atPath: url.path) else { return SyncBaseline() }
        return try decoder.decode(SyncBaseline.self, from: Data(contentsOf: url))
    }

    public func save(_ baseline: SyncBaseline, card: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try encoder.encode(baseline).write(to: file(for: card), options: .atomic)
    }

    private func file(for card: String) -> URL {
        folder.appendingPathComponent("\(CardNaming.sanitize(card, fallback: "card")).json")
    }

    /// Dates stay full-precision doubles: the unchanged-file fast path compares them exactly.
    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private var decoder: JSONDecoder { JSONDecoder() }
}
