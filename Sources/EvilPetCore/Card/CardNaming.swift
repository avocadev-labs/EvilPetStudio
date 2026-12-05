import Foundation

/// File-name rules for the EVIL PET card. FAT32 / exFAT compare names case-insensitively, so every
/// collision check is case-insensitive, and new names never replace an existing file.
public enum CardNaming {
    /// Characters FAT and exFAT reject (plus control characters).
    public static let forbiddenScalars: Set<Unicode.Scalar> = Set("\\/:*?\"<>|".unicodeScalars)
        .union((0..<0x20).compactMap(Unicode.Scalar.init))

    /// Suffix for converted copies, so the original stays untouched next to it.
    public static let convertedSuffix = "_48K"

    public enum Kind: Equatable, Sendable {
        case folder, preset, wav, presetBackup, other
    }

    /// - Parameters:
    ///   - name: a file or folder name.
    ///   - isDirectory: whether it is a folder.
    /// - Returns: what it is on the card.
    public static func kind(of name: String, isDirectory: Bool) -> Kind {
        if isDirectory { return .folder }
        let lower = name.lowercased()
        if lower.hasSuffix(".evl.bak") { return .presetBackup }
        if lower.hasSuffix(".evl") { return .preset }
        if lower.hasSuffix(".wav") { return .wav }
        return .other
    }

    /// macOS and Windows bookkeeping (`._` AppleDouble sidecars, .Trashes, .Spotlight-V100,
    /// .fseventsd, .DS_Store, System Volume Information) that the browser hides.
    public static func isSystemJunk(_ name: String) -> Bool {
        name.hasPrefix(".") || name == "System Volume Information"
    }

    /// A safe name: forbidden characters become `_`, trailing dots / spaces are dropped (FAT strips
    /// them silently), and an empty result becomes `fallback`.
    public static func sanitize(_ name: String, fallback: String = "SAMPLE") -> String {
        let scalars = name.unicodeScalars.map { forbiddenScalars.contains($0) ? "_" : Character($0) }
        var cleaned = String(scalars).trimmingCharacters(in: .whitespaces)
        while cleaned.hasSuffix(".") || cleaned.hasSuffix(" ") { cleaned.removeLast() }
        return cleaned.isEmpty ? fallback : cleaned
    }

    /// Splits a name into stem and extension (with its dot); folders and dotless names have "".
    public static func split(_ name: String) -> (stem: String, ext: String) {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return (name, "") }
        return (String(name[..<dot]), String(name[dot...]))
    }

    /// `desired`, or `stem_2.ext`, `stem_3.ext`… when a name already exists (case-insensitive).
    /// - Parameters:
    ///   - desired: the wanted name.
    ///   - existing: names already in the destination folder.
    public static func unique(_ desired: String, among existing: [String]) -> String {
        let taken = Set(existing.map { $0.lowercased() })
        guard taken.contains(desired.lowercased()) else { return desired }
        let (stem, ext) = split(desired)
        var number = 2
        while taken.contains("\(stem)_\(number)\(ext)".lowercased()) { number += 1 }
        return "\(stem)_\(number)\(ext)"
    }

    /// Name of the 48 kHz / 24-bit / mono copy of `name` (always `.wav`).
    public static func convertedName(for name: String) -> String {
        let stem = split(name).stem
        return stem.uppercased().hasSuffix(convertedSuffix) ? "\(stem).wav" : "\(stem)\(convertedSuffix).wav"
    }

    /// True when two names are the same file on a FAT card.
    public static func same(_ lhs: String, _ rhs: String) -> Bool { lhs.caseInsensitiveCompare(rhs) == .orderedSame }
}
