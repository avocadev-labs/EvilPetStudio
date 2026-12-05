import Foundation

/// The two places CLOUDY.WAV keeps in step: the Mac's local mirror and the PET's SD card.
public enum SyncSide: String, Codable, Sendable, CaseIterable {
    case mac, card

    public var other: SyncSide { self == .mac ? .card : .mac }
    public var title: String { self == .mac ? "Mac" : "Card" }
}

/// One synced item (WAV, `.evl` or folder) as found on one side right now.
public struct SyncItem: Equatable, Codable, Sendable {
    /// `/`-separated path relative to the side's root, in its original letter case.
    public var path: String
    public var isFolder: Bool
    public var size: Int64
    public var modified: Date
    /// SHA-256 hex of the contents; nil for folders.
    public var hash: String?

    public init(path: String, isFolder: Bool, size: Int64 = 0, modified: Date = .distantPast, hash: String? = nil) {
        self.path = path
        self.isFolder = isFolder
        self.size = size
        self.modified = modified
        self.hash = hash
    }

    /// Same contents (folders match folders; files match by hash).
    public func sameContent(as other: SyncItem) -> Bool {
        isFolder == other.isFolder && (isFolder || hash == other.hash)
    }
}

/// Everything found on one side, keyed by `SyncKey`.
public typealias SyncListing = [String: SyncItem]

/// Paths compare the way FAT / exFAT and default APFS do: case-insensitively, after Unicode
/// normalization (APFS may hand back decomposed names that FAT stored composed).
public enum SyncKey {
    /// - Parameter path: a relative path.
    /// - Returns: its comparison key.
    public static func of(_ path: String) -> String { path.precomposedStringWithCanonicalMapping.lowercased() }

    public static func parent(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }

    public static func name(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}

/// What both sides agreed on at the last successful sync, per key. A file's record keeps each
/// side's modification date so an unchanged file is recognised without re-hashing it.
public struct SyncRecord: Equatable, Codable, Sendable {
    public var path: String
    public var isFolder: Bool
    public var size: Int64
    public var hash: String?
    public var macModified: Date?
    public var cardModified: Date?

    public init(path: String, isFolder: Bool, size: Int64, hash: String?, macModified: Date?, cardModified: Date?) {
        self.path = path
        self.isFolder = isFolder
        self.size = size
        self.hash = hash
        self.macModified = macModified
        self.cardModified = cardModified
    }

    public func modified(on side: SyncSide) -> Date? { side == .mac ? macModified : cardModified }
}

/// The saved state for one card.
public struct SyncBaseline: Equatable, Codable, Sendable {
    public var records: [String: SyncRecord]
    public var lastSuccessfulSync: Date?

    public init(records: [String: SyncRecord] = [:], lastSuccessfulSync: Date? = nil) {
        self.records = records
        self.lastSuccessfulSync = lastSuccessfulSync
    }

    /// No sync has happened yet: nothing can count as deleted.
    public var isFirstSync: Bool { lastSuccessfulSync == nil }
}

/// One file operation applied to `side`, read from the other side.
public enum SyncOperation: Equatable, Codable, Sendable {
    case makeFolder(String)
    case copy(String)
    case replace(String)
    case rename(from: String, to: String)
    case delete(String)
    case deleteFolder(String)

    /// The path the operation leaves behind (or removes).
    public var path: String {
        switch self {
        case .makeFolder(let path), .copy(let path), .replace(let path), .delete(let path), .deleteFolder(let path):
            return path
        case .rename(_, let to): return to
        }
    }

    /// Replacing, renaming or deleting something the user may still want.
    public var isDestructive: Bool {
        switch self {
        case .makeFolder, .copy: return false
        case .replace, .rename, .delete, .deleteFolder: return true
        }
    }

    public var verb: String {
        switch self {
        case .makeFolder: return "Create folder"
        case .copy: return "Copy"
        case .replace: return "Replace"
        case .rename: return "Rename"
        case .delete: return "Delete"
        case .deleteFolder: return "Delete folder"
        }
    }
}

/// A planned operation plus why it is planned.
public struct SyncAction: Equatable, Codable, Sendable, Identifiable {
    /// The side that gets written.
    public var target: SyncSide
    public var operation: SyncOperation
    public var reason: String

    public init(target: SyncSide, operation: SyncOperation, reason: String) {
        self.target = target
        self.operation = operation
        self.reason = reason
    }

    public var id: String { "\(target.rawValue):\(operation)" }
    /// The side the data is read from.
    public var source: SyncSide { target.other }
    /// Only non-destructive actions may run without the user ticking them.
    public var needsConfirmation: Bool { operation.isDestructive }
}

/// What changed on one side since the baseline.
public enum SyncChange: String, Equatable, Codable, Sendable {
    case unchanged, added, modified, deleted
}

/// Both sides changed the same item differently; only the user can decide.
public struct SyncConflict: Equatable, Codable, Sendable, Identifiable {
    public var path: String
    public var mac: SyncItem?
    public var card: SyncItem?
    public var macChange: SyncChange
    public var cardChange: SyncChange

    public init(path: String, mac: SyncItem?, card: SyncItem?, macChange: SyncChange, cardChange: SyncChange) {
        self.path = path
        self.mac = mac
        self.card = card
        self.macChange = macChange
        self.cardChange = cardChange
    }

    public var id: String { SyncKey.of(path) }

    public var summary: String {
        if mac?.isFolder != card?.isFolder, mac != nil, card != nil { return "A file on one side is a folder on the other" }
        return "Mac: \(macChange.rawValue) · Card: \(cardChange.rawValue)"
    }
}

public enum SyncResolution: String, Codable, Sendable, CaseIterable {
    case keepMac, keepCard, skip

    public var title: String {
        switch self {
        case .keepMac: return "Keep Mac version"
        case .keepCard: return "Keep Card version"
        case .skip: return "Skip"
        }
    }
}

/// Something the user should know before applying, e.g. a preset that would lose its WAV.
public struct SyncWarning: Equatable, Codable, Sendable, Identifiable {
    public var path: String
    public var message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }

    public var id: String { "\(path)|\(message)" }
}

/// The complete Preview Changes result. Nothing is written while one exists.
public struct SyncPlan: Equatable, Sendable {
    public var actions: [SyncAction]
    public var conflicts: [SyncConflict]
    public var warnings: [SyncWarning]
    /// The listings the plan was made from; the applier re-checks every file against them.
    public var mac: SyncListing
    public var card: SyncListing

    public init(actions: [SyncAction], conflicts: [SyncConflict], warnings: [SyncWarning] = [],
                mac: SyncListing, card: SyncListing) {
        self.actions = actions
        self.conflicts = conflicts
        self.warnings = warnings
        self.mac = mac
        self.card = card
    }

    public var isInSync: Bool { actions.isEmpty && conflicts.isEmpty }

    public func actions(writing side: SyncSide) -> [SyncAction] { actions.filter { $0.target == side } }
}
