import Foundation

/// The outcome of one applied action.
public struct SyncOutcome: Equatable, Codable, Sendable {
    public enum Status: String, Codable, Sendable { case applied, skipped, failed }

    public var action: SyncAction
    public var status: Status
    public var detail: String?
    /// The backup copy of what was replaced or deleted.
    public var backup: String?

    public init(action: SyncAction, status: Status, detail: String? = nil, backup: String? = nil) {
        self.action = action
        self.status = status
        self.detail = detail
        self.backup = backup
    }
}

public struct SyncReport: Equatable, Sendable {
    public var outcomes: [SyncOutcome]
    /// Why the run stopped early (the card went away); nil when every action was attempted.
    public var stopped: String?
    /// The folder holding this run's backups and journal; nil when nothing needed backing up.
    public var backupFolder: URL?

    public var applied: [SyncOutcome] { outcomes.filter { $0.status == .applied } }
    public var skipped: [SyncOutcome] { outcomes.filter { $0.status == .skipped } }
    public var failed: [SyncOutcome] { outcomes.filter { $0.status == .failed } }
    /// Nothing failed and nothing was cut short.
    public var succeeded: Bool { stopped == nil && failed.isEmpty }
}

/// Applies confirmed actions. Every action is re-checked against the listings the preview was made
/// from, so a file that changed after Preview Changes is skipped, never overwritten. A file is
/// copied to the backup folder before it is replaced or deleted, a replacement is written and
/// verified under a hidden name before the original moves aside, and the run stops the moment the
/// card is unavailable. Writes go through `CardFileService` (no overwrite, no `._` sidecars).
/// `.evl` files are copied byte for byte; their contents are never edited.
public struct SyncApplier: Sendable {
    public let mac: URL
    public let card: URL
    /// Backups and journals go to `<backups>/<timestamp>/`.
    public let backups: URL
    /// False while the card is ejecting, unmounted or otherwise unavailable.
    public let isCardAvailable: @Sendable () -> Bool

    public init(mac: URL, card: URL, backups: URL, isCardAvailable: @escaping @Sendable () -> Bool) {
        self.mac = mac
        self.card = card
        self.backups = backups
        self.isCardAvailable = isCardAvailable
    }

    enum Skip: Error { case reason(String) }

    /// - Parameters:
    ///   - actions: the confirmed actions, in any order (they are re-ordered safely).
    ///   - plan: the preview they came from.
    ///   - date: names the backup folder.
    /// - Returns: what happened to each action.
    public func apply(_ actions: [SyncAction], from plan: SyncPlan, at date: Date = Date()) -> SyncReport {
        let run = backups.appendingPathComponent(Self.stamp(date), isDirectory: true)
        var report = SyncReport(outcomes: [], stopped: nil, backupFolder: nil)
        for action in SyncPlanner.ordered(actions) {
            guard cardIsThere() else {
                report.stopped = "The card became unavailable; nothing more was written."
                break
            }
            report.outcomes.append(perform(action, plan: plan, run: run))
            if report.outcomes.last?.backup != nil { report.backupFolder = run }
        }
        if !report.outcomes.isEmpty, (try? writeJournal(report, to: run)) != nil { report.backupFolder = run }
        return report
    }

    private func cardIsThere() -> Bool {
        isCardAvailable() && FileManager.default.fileExists(atPath: card.path)
    }

    private func perform(_ action: SyncAction, plan: SyncPlan, run: URL) -> SyncOutcome {
        do {
            let backup = try execute(action, plan: plan, run: run)
            return SyncOutcome(action: action, status: .applied, backup: backup)
        } catch Skip.reason(let reason) {
            return SyncOutcome(action: action, status: .skipped, detail: reason)
        } catch {
            return SyncOutcome(action: action, status: .failed, detail: error.localizedDescription)
        }
    }

    /// - Returns: the backup's path relative to the run folder, if one was made.
    private func execute(_ action: SyncAction, plan: SyncPlan, run: URL) throws -> String? {
        let target = root(action.target)
        let sourceListing = action.source == .mac ? plan.mac : plan.card
        let targetListing = action.target == .mac ? plan.mac : plan.card
        switch action.operation {
        case .makeFolder(let path):
            if isFolder(target.appendingPathComponent(path)) { throw Skip.reason("Folder already exists.") }
            try ensureFolder(SyncKey.parent(of: path), in: target)
            _ = try CardFileService.makeFolder(SyncKey.name(of: path), in: folderURL(SyncKey.parent(of: path), in: target))
            return nil
        case .copy(let path):
            let expected = try unchanged(path, on: action.source, listing: sourceListing)
            guard !exists(target.appendingPathComponent(path)) else { throw Skip.reason("Already exists on the \(action.target.title) now.") }
            try ensureFolder(SyncKey.parent(of: path), in: target)
            let copied = try CardFileService.copy(root(action.source).appendingPathComponent(path),
                                                  into: folderURL(SyncKey.parent(of: path), in: target), as: SyncKey.name(of: path))
            try verify(copied, matches: expected)
            return nil
        case .replace(let path):
            let expected = try unchanged(path, on: action.source, listing: sourceListing)
            _ = try unchanged(path, on: action.target, listing: targetListing)
            let backup = try back(up: path, on: action.target, into: run)
            try replace(target.appendingPathComponent(path), with: root(action.source).appendingPathComponent(path), expected: expected)
            return backup
        case .rename(let from, let to):
            _ = try unchanged(from, on: action.target, listing: targetListing)
            if SyncKey.of(from) != SyncKey.of(to), exists(target.appendingPathComponent(to)) {
                throw Skip.reason("“\(to)” already exists on the \(action.target.title).")
            }
            try rename(from, to: to, in: target)
            return nil
        case .delete(let path):
            _ = try unchanged(path, on: action.target, listing: targetListing)
            let backup = try back(up: path, on: action.target, into: run)
            let url = target.appendingPathComponent(path)
            CardFileService.removeSidecar(of: url)
            try FileManager.default.removeItem(at: url)
            return backup
        case .deleteFolder(let path):
            try removeEmptyFolder(target.appendingPathComponent(path))
            return nil
        }
    }

    // MARK: - Checks

    /// The file as the preview saw it, after confirming it hasn't changed since.
    private func unchanged(_ path: String, on side: SyncSide, listing: SyncListing) throws -> SyncItem {
        guard let expected = listing[SyncKey.of(path)], !expected.isFolder else {
            throw Skip.reason("“\(path)” was not in the preview.")
        }
        let url = root(side).appendingPathComponent(path)
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
        guard let values, values.isDirectory == false, Int64(values.fileSize ?? -1) == expected.size,
              let modified = values.contentModificationDate, abs(modified.timeIntervalSince(expected.modified)) < 0.001 else {
            throw Skip.reason("“\(path)” changed on the \(side.title) after the preview.")
        }
        return expected
    }

    private func verify(_ url: URL, matches expected: SyncItem) throws {
        guard try SyncScanner.hash(url) == expected.hash else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "“\(url.lastPathComponent)” did not verify after copying."])
        }
    }

    // MARK: - File operations

    /// Copies the target's current file to `<run>/<side>/<path>` (data only).
    private func back(up path: String, on side: SyncSide, into run: URL) throws -> String {
        let relative = "\(side.rawValue)/\(path)"
        let destination = run.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let source = root(side).appendingPathComponent(path)
        guard copyfile(source.path, destination.path, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_EXCL)) == 0,
              try SyncScanner.hash(destination) == SyncScanner.hash(source) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "Could not back up “\(path)”; it was left untouched."])
        }
        return relative
    }

    /// Writes the new file under a hidden name, verifies it, moves the original aside, gives the new
    /// file the original's name, and only then removes the original. Any failure restores it.
    private func replace(_ url: URL, with source: URL, expected: SyncItem) throws {
        let folder = url.deletingLastPathComponent()
        let token = UUID().uuidString.prefix(8)
        let fresh = try CardFileService.copy(source, into: folder, as: ".cloudy-new-\(token)")
        do { try verify(fresh, matches: expected) } catch {
            try? FileManager.default.removeItem(at: fresh)
            throw error
        }
        let aside = try CardFileService.rename(url, to: ".cloudy-old-\(token)")
        do {
            _ = try CardFileService.rename(fresh, to: url.lastPathComponent)
        } catch {
            _ = try? CardFileService.rename(aside, to: url.lastPathComponent)
            try? FileManager.default.removeItem(at: fresh)
            throw error
        }
        try FileManager.default.removeItem(at: aside)
    }

    private func rename(_ from: String, to: String, in root: URL) throws {
        var url = root.appendingPathComponent(from)
        if SyncKey.of(SyncKey.parent(of: from)) != SyncKey.of(SyncKey.parent(of: to)) {
            try ensureFolder(SyncKey.parent(of: to), in: root)
            url = try CardFileService.move(url, into: folderURL(SyncKey.parent(of: to), in: root))
        }
        if url.lastPathComponent != SyncKey.name(of: to) { _ = try CardFileService.rename(url, to: SyncKey.name(of: to)) }
    }

    /// Removes a folder only when nothing but macOS bookkeeping is left in it.
    private func removeEmptyFolder(_ url: URL) throws {
        guard isFolder(url) else { throw Skip.reason("Folder is already gone.") }
        let names = CardFileService.rawNames(in: url)
        guard names.allSatisfy({ $0.hasPrefix("._") || $0 == ".DS_Store" }) else {
            throw Skip.reason("“\(url.lastPathComponent)” still has files in it, so it was kept.")
        }
        CardFileService.removeSidecar(of: url)
        try FileManager.default.removeItem(at: url)
    }

    /// Creates every missing folder along `path`.
    private func ensureFolder(_ path: String, in root: URL) throws {
        var current = ""
        for part in path.split(separator: "/").map(String.init) {
            let parent = current
            current = current.isEmpty ? part : "\(current)/\(part)"
            if !isFolder(folderURL(current, in: root)) { _ = try CardFileService.makeFolder(part, in: folderURL(parent, in: root)) }
        }
    }

    private func writeJournal(_ report: SyncReport, to run: URL) throws {
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report.outcomes).write(to: run.appendingPathComponent("journal.json"), options: .atomic)
    }

    // MARK: - Helpers

    private func root(_ side: SyncSide) -> URL { side == .mac ? mac : card }
    private func folderURL(_ path: String, in root: URL) -> URL { path.isEmpty ? root : root.appendingPathComponent(path, isDirectory: true) }
    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    private func isFolder(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter.string(from: date)
    }
}
