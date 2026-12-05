import Foundation

/// Turns the baseline and both current listings into the Preview Changes plan. Pure: reads and
/// writes nothing. Rules:
/// - a change on one side only is carried to the other side;
/// - the same change on both sides needs nothing;
/// - different changes to the same item on both sides are a conflict for the user;
/// - before the first successful sync nothing counts as deleted, so nothing is deleted;
/// - a file that disappeared and reappeared elsewhere with the same contents is a rename, and is
///   carried over as a rename when the other side still has the original untouched.
public enum SyncPlanner {
    /// - Parameters:
    ///   - baseline: the state at the last successful sync.
    ///   - mac: the local mirror now.
    ///   - card: the SD card now.
    /// - Returns: actions, conflicts and the listings they were planned from (no warnings yet).
    public static func plan(baseline: SyncBaseline, mac: SyncListing, card: SyncListing) -> SyncPlan {
        let listings: [SyncSide: SyncListing] = [.mac: mac, .card: card]
        let changes = SyncSide.allCases.reduce(into: [SyncSide: [String: SyncChange]]()) {
            $0[$1] = Self.changes(listings[$1] ?? [:], baseline: baseline)
        }
        var handled = Set<String>()
        var actions: [SyncAction] = []
        for side in SyncSide.allCases {
            for (from, to) in renames(listings[side] ?? [:], changes: changes[side] ?? [:], baseline: baseline)
            where canCarryRename(from: from, to: to, onto: side.other, listings: listings, changes: changes) {
                let fromPath = baseline.records[from]?.path ?? from
                let toPath = listings[side]?[to]?.path ?? to
                actions.append(SyncAction(target: side.other, operation: .rename(from: fromPath, to: toPath),
                                          reason: "Renamed on \(side.title) from “\(SyncKey.name(of: fromPath))”"))
                handled.formUnion([from, to])
            }
        }
        var conflicts: [SyncConflict] = []
        let keys = Set(mac.keys).union(card.keys).union(baseline.records.keys).subtracting(handled)
        for key in keys.sorted() {
            let macChange = changes[.mac]?[key] ?? .unchanged
            let cardChange = changes[.card]?[key] ?? .unchanged
            switch (macChange, cardChange) {
            case (.unchanged, .unchanged):
                continue
            case (_, .unchanged), (.unchanged, _):
                let source: SyncSide = macChange == .unchanged ? .card : .mac
                let change = source == .mac ? macChange : cardChange
                if let action = carry(change, key: key, from: source, listings: listings) {
                    actions.append(action)
                } else {
                    conflicts.append(conflict(key, mac, card, baseline, macChange, cardChange))
                }
            default:
                if agree(mac[key], card[key]) { continue }
                conflicts.append(conflict(key, mac, card, baseline, macChange, cardChange))
            }
        }
        return SyncPlan(actions: ordered(actions), conflicts: conflicts, mac: mac, card: card)
    }

    /// The actions that settle `conflict` the way the user chose.
    public static func actions(resolving conflict: SyncConflict, with resolution: SyncResolution) -> [SyncAction] {
        guard resolution != .skip else { return [] }
        let winner: SyncSide = resolution == .keepMac ? .mac : .card
        let kept = winner == .mac ? conflict.mac : conflict.card
        let replaced = winner == .mac ? conflict.card : conflict.mac
        let reason = "Conflict resolved: keep \(winner.title) version"
        var operations: [SyncOperation] = []
        if let replaced, kept == nil || replaced.isFolder != kept?.isFolder {
            operations.append(replaced.isFolder ? .deleteFolder(replaced.path) : .delete(replaced.path))
        }
        if let kept {
            if kept.isFolder {
                if replaced?.isFolder != true { operations.append(.makeFolder(kept.path)) }
            } else {
                operations.append(replaced?.isFolder == false ? .replace(kept.path) : .copy(kept.path))
            }
        }
        return operations.map { SyncAction(target: winner.other, operation: $0, reason: reason) }
    }

    /// What happened to each key on one side since the baseline. Keys absent on this side and
    /// absent from the baseline are not listed (they count as unchanged).
    static func changes(_ listing: SyncListing, baseline: SyncBaseline) -> [String: SyncChange] {
        var result: [String: SyncChange] = [:]
        for (key, item) in listing {
            guard let record = baseline.records[key] else { result[key] = .added; continue }
            let same = record.isFolder == item.isFolder && (item.isFolder || record.hash == item.hash)
            result[key] = same ? .unchanged : .modified
        }
        for key in baseline.records.keys where listing[key] == nil { result[key] = .deleted }
        return result
    }

    /// Deleted files paired with added files of identical contents, when the pairing is unique.
    static func renames(_ listing: SyncListing, changes: [String: SyncChange], baseline: SyncBaseline) -> [(String, String)] {
        let deleted = changes.filter { $0.value == .deleted }.keys.filter { baseline.records[$0]?.isFolder == false }
        let added = changes.filter { $0.value == .added }.keys.filter { listing[$0]?.isFolder == false }
        let deletedByHash = Dictionary(grouping: deleted) { baseline.records[$0]?.hash ?? "" }
        let addedByHash = Dictionary(grouping: added) { listing[$0]?.hash ?? "" }
        return deletedByHash.compactMap { hash, froms in
            guard !hash.isEmpty, froms.count == 1, let tos = addedByHash[hash], tos.count == 1 else { return nil }
            return (froms[0], tos[0])
        }.sorted { $0.0 < $1.0 }
    }

    /// The other side still has the original, untouched, and nothing in the new spot.
    private static func canCarryRename(from: String, to: String, onto side: SyncSide,
                                       listings: [SyncSide: SyncListing], changes: [SyncSide: [String: SyncChange]]) -> Bool {
        let listing = listings[side] ?? [:]
        return listing[from] != nil && (changes[side]?[from] ?? .unchanged) == .unchanged && listing[to] == nil
    }

    /// A one-sided change as an action on the other side; nil when it can't be carried over
    /// safely (a file where the other side has a folder, or the reverse).
    private static func carry(_ change: SyncChange, key: String, from source: SyncSide,
                              listings: [SyncSide: SyncListing]) -> SyncAction? {
        let item = listings[source]?[key]
        let existing = listings[source.other]?[key]
        let operation: SyncOperation?
        switch (change, item, existing) {
        case (.deleted, _, let existing?):
            operation = existing.isFolder ? .deleteFolder(existing.path) : .delete(existing.path)
        case (.deleted, _, nil):
            return nil
        case (_, let item?, nil):
            operation = item.isFolder ? .makeFolder(item.path) : .copy(item.path)
        case (_, let item?, let existing?) where !item.isFolder && !existing.isFolder:
            operation = .replace(existing.path)
        default:
            operation = nil
        }
        guard let operation else { return nil }
        let reason = change == .deleted ? "Deleted on \(source.title)" : (change == .added ? "New on \(source.title)" : "Changed on \(source.title)")
        return SyncAction(target: source.other, operation: operation, reason: reason)
    }

    private static func agree(_ mac: SyncItem?, _ card: SyncItem?) -> Bool {
        switch (mac, card) {
        case (nil, nil): return true
        case (let mac?, let card?): return mac.sameContent(as: card)
        default: return false
        }
    }

    private static func conflict(_ key: String, _ mac: SyncListing, _ card: SyncListing, _ baseline: SyncBaseline,
                                 _ macChange: SyncChange, _ cardChange: SyncChange) -> SyncConflict {
        let path = mac[key]?.path ?? card[key]?.path ?? baseline.records[key]?.path ?? key
        return SyncConflict(path: path, mac: mac[key], card: card[key], macChange: macChange, cardChange: cardChange)
    }

    /// Folders first (shallow to deep), then renames, copies, replacements, file deletions, and
    /// folder deletions last (deep to shallow, so each is empty by then).
    public static func ordered(_ actions: [SyncAction]) -> [SyncAction] {
        func rank(_ operation: SyncOperation) -> Int {
            switch operation {
            case .makeFolder: return 0
            case .rename: return 1
            case .copy: return 2
            case .replace: return 3
            case .delete: return 4
            case .deleteFolder: return 5
            }
        }
        func depth(_ path: String) -> Int { path.split(separator: "/").count }
        return actions.sorted { lhs, rhs in
            let (left, right) = (rank(lhs.operation), rank(rhs.operation))
            if left != right { return left < right }
            let (leftDepth, rightDepth) = (depth(lhs.operation.path), depth(rhs.operation.path))
            if leftDepth != rightDepth { return left == 5 ? leftDepth > rightDepth : leftDepth < rightDepth }
            return SyncKey.of(lhs.operation.path) < SyncKey.of(rhs.operation.path)
        }
    }
}
