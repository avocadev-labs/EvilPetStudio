import Foundation

/// Warns where a plan would break a preset's link to its WAV. A preset's `file` key is a bare WAV
/// name in the preset's own folder, and sync never edits `.evl` contents, so a renamed or deleted
/// WAV leaves its presets pointing at nothing. Presets of live sources (line / mic / radio) carry
/// a `file` key that never existed; those are not flagged.
public enum SyncReferences {
    /// Reads the `file` key of the preset at a path on a side; nil if it can't be read.
    public typealias PresetReader = (SyncSide, String) -> String?

    /// The default reader: parses the `.evl` under the side's root, read-only.
    public static func diskReader(mac: URL, card: URL) -> PresetReader {
        { side, path in
            let root = side == .mac ? mac : card
            guard let data = try? Data(contentsOf: root.appendingPathComponent(path)) else { return nil }
            return (try? EVLPreset.parse(data))?.file
        }
    }

    /// - Parameters:
    ///   - plan: the plan to check.
    ///   - read: how to read a preset's `file` key.
    /// - Returns: `plan` with its warnings filled in.
    public static func annotate(_ plan: SyncPlan, read: PresetReader) -> SyncPlan {
        var result = plan
        result.warnings = plan.actions.flatMap { warnings(for: $0, in: plan, read: read) }
        return result
    }

    private static func warnings(for action: SyncAction, in plan: SyncPlan, read: PresetReader) -> [SyncWarning] {
        switch action.operation {
        case .delete(let path) where isWAV(path):
            return presets(on: action.target, using: path, in: plan, read: read).map {
                SyncWarning(path: $0, message: "“\(SyncKey.name(of: $0))” uses “\(SyncKey.name(of: path))”, which will be deleted from the \(action.target.title).")
            }
        case .rename(let from, let to) where isWAV(from):
            return presets(on: action.target, using: from, in: plan, read: read).map {
                SyncWarning(path: $0, message: "“\(SyncKey.name(of: $0))” still points at “\(SyncKey.name(of: from))” after it is renamed to “\(SyncKey.name(of: to))” (preset contents are never edited).")
            }
        case .copy(let path) where isPreset(path), .replace(let path) where isPreset(path):
            return missingSample(of: path, writing: action.target, in: plan, read: read)
        default:
            return []
        }
    }

    /// Presets on `side` in the WAV's folder that reference it and are not themselves going away.
    private static func presets(on side: SyncSide, using wav: String, in plan: SyncPlan, read: PresetReader) -> [String] {
        let folder = SyncKey.parent(of: wav)
        let leaving = Set(plan.actions(writing: side).compactMap { action -> String? in
            switch action.operation {
            case .delete(let path): return SyncKey.of(path)
            case .rename(let from, _): return SyncKey.of(from)
            default: return nil
            }
        })
        let listing = side == .mac ? plan.mac : plan.card
        return listing.values
            .filter { !$0.isFolder && isPreset($0.path) && SyncKey.parent(of: $0.path) == folder && !leaving.contains(SyncKey.of($0.path)) }
            .filter { read(side, $0.path).map { CardNaming.same($0, SyncKey.name(of: wav)) } ?? false }
            .map(\.path).sorted()
    }

    /// A preset copied to `target` whose WAV exists on the source but will not exist on `target`.
    private static func missingSample(of preset: String, writing target: SyncSide, in plan: SyncPlan, read: PresetReader) -> [SyncWarning] {
        guard let file = read(target.other, preset), !file.isEmpty else { return [] }
        let wav = SyncKey.of(SyncKey.parent(of: preset).isEmpty ? file : "\(SyncKey.parent(of: preset))/\(file)")
        let source = target == .mac ? plan.card : plan.mac
        let destination = target == .mac ? plan.mac : plan.card
        guard source[wav] != nil, destination[wav] == nil else { return [] }
        let arriving = plan.actions(writing: target).contains { SyncKey.of($0.operation.path) == wav }
        guard !arriving else { return [] }
        return [SyncWarning(path: preset, message: "“\(SyncKey.name(of: preset))” needs “\(file)”, which will not be on the \(target.title).")]
    }

    private static func isWAV(_ path: String) -> Bool { CardNaming.kind(of: SyncKey.name(of: path), isDirectory: false) == .wav }
    private static func isPreset(_ path: String) -> Bool { CardNaming.kind(of: SyncKey.name(of: path), isDirectory: false) == .preset }
}
