import AppKit
import Combine
import EvilPetCore
import Foundation

/// State of the card's Sample Browser, shared by the slot popover and the expanded window. Follows
/// the associated card (CardMonitor), rescans on insertion and on any change under it, and runs
/// file operations in the background. Copying to the card puts files on the card only: the PET
/// sees them once the card is back in the PET and they are chosen there.
@MainActor
final class CardBrowserModel: ObservableObject {
    static let shared = CardBrowserModel()

    struct Status: Equatable {
        enum Tone { case info, success, warning, failure }
        var text: String
        var tone: Tone
    }

    /// An action waiting for the user's OK, with the reason it needs one.
    struct Confirmation: Identifiable {
        let id = UUID()
        var title: String
        var message: String
        var action: String
        var perform: () -> Void
    }

    @Published private(set) var root: URL?
    @Published private(set) var index = CardIndex(entries: [])
    @Published private(set) var scanning = false
    /// `._` AppleDouble files on the card (left by Finder copies); the PET lists them as WAVs.
    @Published private(set) var sidecarCount = 0
    @Published private(set) var busy: String?
    @Published var folder = ""
    @Published var query = ""
    @Published var sort = CardSort.name
    @Published var ascending = true
    @Published var selection: String?
    @Published var status: Status?
    @Published var confirmation: Confirmation?
    @Published var convertOnImport = UserDefaults.standard.bool(forKey: "card.convertOnImport") {
        didSet { UserDefaults.standard.set(convertOnImport, forKey: "card.convertOnImport") }
    }
    /// OLED waveform peaks by file path + size + date.
    @Published private(set) var peaks: [String: [Float]] = [:]

    nonisolated static let waveformColumns = 124

    private var watcher: CardWatcher?
    private var cancellable: AnyCancellable?
    private var rescanPending = false
    private var loadingPeaks: Set<String> = []
    /// Set while our own Eject runs, so the unmount reads as an eject, not a removal.
    private var ejecting = false

    private init() {
        cancellable = CardMonitor.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in MainActor.assumeIsolated { self?.followCard() } }
        followCard()
    }

    // MARK: Listing

    var visibleEntries: [CardEntry] {
        let base = query.trimmingCharacters(in: .whitespaces).isEmpty ? index.children(of: folder) : index.search(query)
        return CardIndex.sorted(base, by: sort, ascending: ascending)
    }

    var selectedEntry: CardEntry? { selection.flatMap(index.entry) }

    var folders: [CardEntry] { index.entries.filter { $0.kind == .folder }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending } }

    func url(_ path: String) -> URL? {
        guard let root else { return nil }
        return path.isEmpty ? root : root.appendingPathComponent(path)
    }

    func open(_ entry: CardEntry) {
        if entry.kind == .folder {
            folder = entry.path
            query = ""
            selection = nil
        } else if let url = url(entry.path), entry.kind == .wav {
            SampleAudition.shared.toggle(url)
        }
    }

    func goUp() { folder = CardIndex.parent(of: folder) }

    /// Waveform peaks for a WAV: nil while not loaded, empty when it cannot be decoded.
    func waveform(for entry: CardEntry) -> [Float]? { peaks[peakKey(entry)] }

    /// Decodes a WAV's peaks once per file version (call from a view's task, not its body).
    func loadWaveform(for entry: CardEntry) {
        let key = peakKey(entry)
        guard peaks[key] == nil, !loadingPeaks.contains(key), let url = url(entry.path) else { return }
        loadingPeaks.insert(key)
        Task.detached(priority: .userInitiated) {
            let result = (try? CardFileService.peaks(of: url, columns: Self.waveformColumns)) ?? []
            await MainActor.run {
                self.loadingPeaks.remove(key)
                self.peaks[key] = result
            }
        }
    }

    func peakKey(_ entry: CardEntry) -> String {
        "\(entry.path)|\(entry.size)|\(entry.modified?.timeIntervalSince1970 ?? 0)"
    }

    // MARK: Card lifecycle

    private func followCard() {
        let mounted = CardMonitor.shared.card?.volumePath
        guard mounted != root else { return }
        SampleAudition.shared.stop()
        root = mounted
        index = CardIndex(entries: [])
        folder = ""
        selection = nil
        peaks = [:]
        sidecarCount = 0
        watcher = nil
        if let mounted { watch(mounted) }
        if mounted != nil {
            status = Status(text: "Card mounted on this Mac.", tone: .info)
            rescan()
        } else if ejecting {
            ejecting = false
            status = Status(text: "Card ejected — safe to remove.", tone: .success)
        } else {
            status = Status(text: "Card removed from this Mac.", tone: .info)
        }
    }

    private func watch(_ root: URL) {
        watcher = CardWatcher(root: root) { [weak self] in MainActor.assumeIsolated { self?.rescan() } }
    }

    /// Re-reads the card (unchanged files are reused); coalesces requests while a scan runs.
    func rescan() {
        guard let root else { return }
        guard !scanning else { rescanPending = true; return }
        scanning = true
        let previous = index
        Task.detached(priority: .userInitiated) {
            let next = CardIndex.scan(root, reusing: previous)
            let sidecars = CardFileService.sidecars(under: root).count
            await MainActor.run {
                if root == self.root { self.sidecarCount = sidecars }
                self.finishScan(next, of: root)
            }
        }
    }

    private func finishScan(_ next: CardIndex, of scanned: URL) {
        scanning = false
        guard scanned == root else { return }
        if next != index { index = next }
        if !folder.isEmpty, index.entry(folder)?.kind != .folder { folder = "" }
        if let selection, index.entry(selection) == nil { self.selection = nil }
        if rescanPending { rescanPending = false; rescan() }
    }

    /// Deletes the card's `._` AppleDouble files after confirmation. They hold only Finder metadata.
    func cleanSidecars() {
        guard let root else { return }
        confirmation = Confirmation(
            title: "Remove \(sidecarCount) “._” file\(sidecarCount == 1 ? "" : "s")?",
            message: "macOS writes these metadata files next to files copied to FAT/exFAT cards. They contain no audio and no preset data, but the PET's browser can list them as broken WAVs.",
            action: "Remove") { [weak self] in
                self?.run("Removed macOS “._” files.") {
                    for sidecar in CardFileService.sidecars(under: root) { try FileManager.default.removeItem(at: sidecar) }
                }
            }
    }

    func revealInFinder() {
        guard let target = selection.flatMap(url) ?? url(folder) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }

    /// Unmounts and ejects the card (like Finder's Eject). Playback on it stops first.
    func eject() {
        guard let root else { return }
        SampleAudition.shared.stop(onVolume: root)
        watcher = nil
        ejecting = true
        busy = "Ejecting…"
        Task.detached {
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: root)
                await MainActor.run { self.busy = nil }
            } catch {
                await MainActor.run {
                    self.busy = nil
                    self.ejecting = false
                    self.status = Status(text: "Not ejected: \(error.localizedDescription)", tone: .failure)
                    self.watch(root)
                }
            }
        }
    }

    // MARK: Import

    /// Copies WAV files dropped from Finder into the current folder. Each name is made FAT-safe and
    /// unique; nothing on the card is replaced. With "Convert" on, files that are not already 48 kHz
    /// 24-bit mono are written converted; the originals on the Mac are never changed.
    func importFiles(_ sources: [URL], into destination: String? = nil) {
        let firmware = sources.filter { FirmwareImage.isFirmwareName($0.lastPathComponent) }
        if !firmware.isEmpty { installFirmware(firmware) }
        let sources = sources.filter { !FirmwareImage.isFirmwareName($0.lastPathComponent) }
        guard !sources.isEmpty, let root, let folderURL = url(destination ?? folder) else { return }
        let target = destination ?? folder
        let existing = index.children(of: target).map(\.name)
        let convert = convertOnImport
        let available = CardMonitor.shared.card.flatMap { CardMonitor.shared.capacity(of: $0)?.available }
        busy = "Copying \(sources.count) file\(sources.count == 1 ? "" : "s")…"
        Task.detached(priority: .userInitiated) {
            let report = Self.performImport(sources, into: folderURL, existing: existing, convert: convert, available: available)
            await MainActor.run {
                self.busy = nil
                self.status = report
                if root == self.root { self.rescan() }
            }
        }
    }

    private nonisolated static func performImport(_ sources: [URL], into folder: URL, existing: [String], convert: Bool,
                                                  available: Int64?) -> Status {
        var names = existing
        var copied: [String] = [], skipped: [String] = []
        var budget = available ?? .max
        for source in sources {
            let name = source.lastPathComponent
            guard CardNaming.kind(of: name, isDirectory: source.hasDirectoryPath) == .wav else {
                skipped.append("\(name): not a WAV file"); continue
            }
            guard let info = try? WAVInfo.parse(fileAt: source) else { skipped.append("\(name): unreadable WAV"); continue }
            let compatibility = EvilPetCompatibility.check(info)
            let finalName = CardNaming.unique(CardNaming.sanitize(convert ? CardNaming.split(name).stem + ".wav" : name), among: names)
            do {
                if convert && compatibility.benefitsFromConversion {
                    let data = try CardFileService.convertToNative(source)
                    guard Int64(data.count) < budget else { skipped.append("\(name): not enough space"); continue }
                    _ = try CardFileService.write(data, into: folder, as: finalName)
                    budget -= Int64(data.count)
                } else {
                    guard compatibility.level != .unsupported else {
                        skipped.append("\(name): \(compatibility.notes.first ?? "unsupported") (turn on Convert)"); continue
                    }
                    let bytes = Int64((try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
                    guard bytes < budget else { skipped.append("\(name): not enough space"); continue }
                    _ = try CardFileService.copy(source, into: folder, as: finalName)
                    budget -= bytes
                }
                names.append(finalName)
                copied.append(finalName)
            } catch {
                skipped.append("\(name): \(error.localizedDescription)")
            }
        }
        var text = copied.isEmpty ? "Nothing copied." : "Copied \(copied.count) to the card (\(copied.prefix(3).joined(separator: ", "))\(copied.count > 3 ? "…" : "")). The PET can load it with LOAD WAV once the card is back in the PET."
        if !skipped.isEmpty { text += " Skipped: " + skipped.joined(separator: "; ") }
        return Status(text: text, tone: skipped.isEmpty ? .success : copied.isEmpty ? .failure : .warning)
    }

    // MARK: Firmware

    /// Puts a dropped `evilpet*.fw` in the card root, wherever it was dropped, after the same header
    /// checks the PET makes; older update files go to OLD FIRMWARE so the PET sees only this one.
    func installFirmware(_ sources: [URL]) {
        guard let root else { status = Status(text: "Insert the EVIL PET card first.", tone: .failure); return }
        guard sources.count == 1, let source = sources.first else {
            status = Status(text: "Drop one firmware file at a time: the PET can only take one update.", tone: .failure); return
        }
        busy = "Checking \(source.lastPathComponent)…"
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try FirmwareInstaller.install(source, onCard: root) }
            }.value
            busy = nil
            switch result {
            case .success(let outcome): status = Self.firmwareStatus(outcome)
            case .failure(let error):
                status = Status(text: "\(source.lastPathComponent) not copied: \(error.localizedDescription)", tone: .failure)
            }
            if root == self.root { rescan() }
        }
    }

    private static func firmwareStatus(_ outcome: FirmwareInstaller.Outcome) -> Status {
        if outcome.alreadyOnCard {
            return Status(text: "Firmware \(outcome.version) (\(outcome.installed)) is already on the card. Nothing changed.", tone: .success)
        }
        var text = "Firmware \(outcome.version) checked and copied to the card root as \(outcome.installed)."
        if !outcome.archived.isEmpty {
            text += " Moved \(outcome.archived.joined(separator: ", ")) to \(FirmwareInstaller.archiveFolder)."
        }
        text += " Put the card in the PET and follow the update steps in the release notes."
        return Status(text: text, tone: .success)
    }

    // MARK: Organize

    /// Writes a 48 kHz / 24-bit / mono copy next to a card WAV; the original stays as it is.
    func convert(_ entry: CardEntry) {
        guard let source = url(entry.path), let folderURL = url(entry.folder) else { return }
        let name = CardNaming.unique(CardNaming.convertedName(for: entry.name), among: index.children(of: entry.folder).map(\.name))
        busy = "Converting \(entry.name)…"
        Task.detached(priority: .userInitiated) {
            let result: Status
            do {
                _ = try CardFileService.write(try CardFileService.convertToNative(source), into: folderURL, as: name)
                result = Status(text: "Wrote \(name) (48 kHz, 24-bit, mono). \(entry.name) is unchanged.", tone: .success)
            } catch {
                result = Status(text: "Conversion failed: \(error.localizedDescription)", tone: .failure)
            }
            await MainActor.run { self.busy = nil; self.status = result; self.rescan() }
        }
    }

    func makeFolder(named raw: String) {
        guard let parent = url(folder) else { return }
        let name = CardNaming.unique(CardNaming.sanitize(raw, fallback: "NEW FOLDER"), among: index.children(of: folder).map(\.name))
        run("Created folder \(name).") { _ = try CardFileService.makeFolder(name, in: parent) }
    }

    /// Renames, asking first when the entry is a preset, a WAV that presets load, or a folder with presets.
    func rename(_ entry: CardEntry, to raw: String) {
        let name = CardNaming.sanitize(raw)
        guard name != entry.name else { return }
        let siblings = index.children(of: entry.folder).filter { $0.path != entry.path }.map(\.name)
        guard !siblings.contains(where: { CardNaming.same($0, name) }) else {
            status = Status(text: "“\(name)” already exists here — choose another name.", tone: .failure); return
        }
        let perform = { [weak self] in
            guard let self, let url = self.url(entry.path) else { return }
            self.run("Renamed \(entry.name) → \(name).") {
                _ = try CardFileService.rename(url, to: name)
                await MainActor.run { self.selection = CardIndex.join(entry.folder, name) }
            }
        }
        confirmIfNeeded(entry, verb: "Rename", perform: perform)
    }

    /// Moves into another folder, asking first like `rename`.
    func move(_ entry: CardEntry, to destination: String) {
        guard !CardNaming.same(destination, entry.folder), !destination.lowercased().hasPrefix(entry.path.lowercased() + "/"),
              !CardNaming.same(destination, entry.path) else { return }
        guard !index.children(of: destination).contains(where: { CardNaming.same($0.name, entry.name) }) else {
            status = Status(text: "“\(entry.name)” already exists in \(destination.isEmpty ? "the card root" : destination).", tone: .failure); return
        }
        let perform = { [weak self] in
            guard let self, let url = self.url(entry.path), let target = self.url(destination) else { return }
            self.run("Moved \(entry.name) to \(destination.isEmpty ? "the card root" : destination).") {
                _ = try CardFileService.move(url, into: target)
            }
        }
        confirmIfNeeded(entry, verb: "Move", perform: perform)
    }

    private func confirmIfNeeded(_ entry: CardEntry, verb: String, perform: @escaping () -> Void) {
        guard let reason = index.confirmationReason(renamingOrMoving: entry) else { perform(); return }
        confirmation = Confirmation(title: "\(verb) “\(entry.name)”?", message: reason, action: "\(verb) Anyway", perform: perform)
    }

    private func run(_ success: String, _ operation: @escaping @Sendable () async throws -> Void) {
        Task {
            do {
                try await Task.detached(priority: .userInitiated) { try await operation() }.value
                status = Status(text: success, tone: .success)
            } catch {
                status = Status(text: error.localizedDescription, tone: .failure)
            }
            rescan()
        }
    }
}
