import Foundation

/// One file or folder on the card, with what the scan learned about it.
public struct CardEntry: Equatable, Sendable, Identifiable {
    /// Path relative to the card root, "/"-separated ("" is the root itself, never an entry).
    public var path: String
    public var kind: CardNaming.Kind
    public var size: Int64
    public var modified: Date?
    /// Parsed WAV format (WAV files only).
    public var wav: WAVInfo?
    /// Parsed preset (presets only).
    public var preset: EVLPreset?
    /// Why the WAV or preset could not be read.
    public var readError: String?

    public init(path: String, kind: CardNaming.Kind, size: Int64 = 0, modified: Date? = nil,
                wav: WAVInfo? = nil, preset: EVLPreset? = nil, readError: String? = nil) {
        self.path = path
        self.kind = kind
        self.size = size
        self.modified = modified
        self.wav = wav
        self.preset = preset
        self.readError = readError
    }

    public var id: String { path }
    public var name: String { path.split(separator: "/").last.map(String.init) ?? path }
    /// The containing folder's relative path ("" for the card root).
    public var folder: String { CardIndex.parent(of: path) }
    public var compatibility: WAVCompatibility? { wav.map(EvilPetCompatibility.check) }
}

/// How a preset's `file` key resolves on the card.
public enum PresetReference: Equatable, Sendable {
    /// No `file` key.
    case none
    case resolved(CardEntry)
    /// The named WAV is not next to the preset. Presets saved without a recording (live input)
    /// often keep a key naming themselves, so this is a warning, not damage.
    case missing(String)
}

public enum CardSort: String, CaseIterable, Sendable {
    case name, kind, size, duration, modified

    public var title: String {
        switch self {
        case .name: return "Name"
        case .kind: return "Type"
        case .size: return "Size"
        case .duration: return "Length"
        case .modified: return "Date"
        }
    }
}

/// The scanned card: listing, search, sorting and preset ↔ WAV pairing. Pure apart from `scan`.
public struct CardIndex: Equatable, Sendable {
    public private(set) var entries: [CardEntry]
    private var byPath: [String: Int]

    public init(entries: [CardEntry]) {
        self.entries = entries
        byPath = Dictionary(entries.enumerated().map { ($1.path.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
    }

    public static func == (lhs: CardIndex, rhs: CardIndex) -> Bool { lhs.entries == rhs.entries }

    public static func parent(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }

    public static func join(_ folder: String, _ name: String) -> String { folder.isEmpty ? name : "\(folder)/\(name)" }

    /// Case-insensitive lookup, as on a FAT card.
    public func entry(_ path: String) -> CardEntry? { byPath[path.lowercased()].map { entries[$0] } }

    /// Direct children of a folder.
    public func children(of folder: String) -> [CardEntry] {
        entries.filter { CardNaming.same($0.folder, folder) }
    }

    /// Entries anywhere on the card whose name contains every word of `query` (case- and
    /// diacritic-insensitive).
    public func search(_ query: String) -> [CardEntry] {
        let words = query.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return entries }
        return entries.filter { entry in
            words.allSatisfy { entry.name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// Folders first, then by `key`; ties by name.
    public static func sorted(_ entries: [CardEntry], by key: CardSort, ascending: Bool) -> [CardEntry] {
        entries.sorted { lhs, rhs in
            if (lhs.kind == .folder) != (rhs.kind == .folder) { return lhs.kind == .folder }
            let order = compare(lhs, rhs, key)
            if order != .orderedSame { return ascending ? order == .orderedAscending : order == .orderedDescending }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func compare(_ lhs: CardEntry, _ rhs: CardEntry, _ key: CardSort) -> ComparisonResult {
        func order<T: Comparable>(_ a: T, _ b: T) -> ComparisonResult { a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame }
        switch key {
        case .name: return lhs.name.localizedStandardCompare(rhs.name)
        case .kind: return order(kindRank(lhs.kind), kindRank(rhs.kind))
        case .size: return order(lhs.size, rhs.size)
        case .duration: return order(lhs.wav?.duration ?? -1, rhs.wav?.duration ?? -1)
        case .modified: return order(lhs.modified ?? .distantPast, rhs.modified ?? .distantPast)
        }
    }

    private static func kindRank(_ kind: CardNaming.Kind) -> Int {
        switch kind {
        case .folder: return 0
        case .preset: return 1
        case .wav: return 2
        case .presetBackup: return 3
        case .other: return 4
        }
    }

    /// How a preset's `file` key resolves: a WAV with that name in the preset's own folder.
    public func reference(of preset: CardEntry) -> PresetReference {
        guard let file = preset.preset?.file else { return .none }
        if let wav = entry(Self.join(preset.folder, file)), wav.kind == .wav { return .resolved(wav) }
        return .missing(file)
    }

    /// Presets in the same folder whose `file` key names this WAV.
    public func presets(using wav: CardEntry) -> [CardEntry] {
        children(of: wav.folder).filter { $0.kind == .preset && $0.preset?.file.map { CardNaming.same($0, wav.name) } == true }
    }

    /// Why an operation on `entry` needs the user's confirmation, or nil when it is harmless.
    /// Presets are never rewritten, so renaming or moving a referenced WAV breaks those presets.
    public func confirmationReason(renamingOrMoving entry: CardEntry) -> String? {
        switch entry.kind {
        case .preset:
            return "“\(entry.name)” is an EVIL PET preset. Renaming or moving it changes the PET's preset list and Program Change order. The preset's contents are not modified."
        case .wav:
            let users = presets(using: entry)
            guard !users.isEmpty else { return nil }
            let names = users.prefix(4).map(\.name).joined(separator: ", ") + (users.count > 4 ? " and \(users.count - 4) more" : "")
            return "\(users.count == 1 ? "Preset \(names) loads" : "\(users.count) presets (\(names)) load") “\(entry.name)”. Presets are not edited, so after this they will load without their sample."
        case .folder:
            let inside = entries.filter { $0.path.lowercased().hasPrefix(entry.path.lowercased() + "/") && $0.kind == .preset }
            return inside.isEmpty ? nil : "“\(entry.name)” contains \(inside.count) preset\(inside.count == 1 ? "" : "s"). Renaming or moving it changes where the PET finds them."
        case .presetBackup, .other:
            return nil
        }
    }

    /// Scans `root` recursively, reading WAV headers and preset JSON (read-only).
    /// - Parameters:
    ///   - root: the mounted card (or any folder).
    ///   - previous: an earlier scan; files with the same size and date are not re-read.
    /// - Returns: the index; system bookkeeping files are skipped.
    public static func scan(_ root: URL, reusing previous: CardIndex? = nil) -> CardIndex {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [],
                                                          errorHandler: { _, _ in true }) else { return CardIndex(entries: []) }
        let rootPath = root.resolvingSymlinksInPath().path
        var entries: [CardEntry] = []
        for case let url as URL in walker {
            let name = url.lastPathComponent
            if CardNaming.isSystemJunk(name) {
                walker.skipDescendants()
                continue
            }
            let values = try? url.resourceValues(forKeys: Set(keys))
            let path = String(url.resolvingSymlinksInPath().path.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let size = Int64(values?.fileSize ?? 0), modified = values?.contentModificationDate
            if let known = previous?.entry(path), known.path == path, known.size == size, known.modified == modified, known.kind != .folder {
                entries.append(known)
                continue
            }
            entries.append(read(url, path: path, isDirectory: values?.isDirectory ?? false,
                                size: size, modified: modified))
        }
        return CardIndex(entries: entries)
    }

    /// One entry's metadata, plus the WAV header or preset JSON.
    public static func read(_ url: URL, path: String, isDirectory: Bool, size: Int64, modified: Date?) -> CardEntry {
        var entry = CardEntry(path: path, kind: CardNaming.kind(of: url.lastPathComponent, isDirectory: isDirectory),
                              size: size, modified: modified)
        do {
            switch entry.kind {
            case .wav: entry.wav = try WAVInfo.parse(fileAt: url)
            case .preset: entry.preset = try EVLPreset.parse(Data(contentsOf: url))
            case .folder, .presetBackup, .other: break
            }
        } catch {
            entry.readError = entry.kind == .wav ? "Not a readable WAV file" : "Not a readable preset (invalid JSON)"
        }
        return entry
    }
}
