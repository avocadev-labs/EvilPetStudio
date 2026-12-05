import AppKit
import Combine
import CryptoKit
import EvilPetCore
import Foundation

/// Where CLOUDY.WAV keeps things, and its switches. Defaults live here only.
enum CardSyncDefaults {
    static let hardware = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Music/Music Production/Hardware/Evil Pet", isDirectory: true)
    /// The existing local copy of the card (flat, same names as on the card).
    static let mirror = hardware.appendingPathComponent("Evil Pet Presets Backup CARD", isDirectory: true)
    static let backups = hardware.appendingPathComponent("CLOUDY.WAV Backups", isDirectory: true)

    static let mirrorKey = "cardSync.mirrorPath"
    static let previewOnInsertKey = "cardSync.previewOnInsert"
    static let copyAdditionsOnInsertKey = "cardSync.copyAdditionsOnInsert"
}

/// CLOUDY.WAV: two-way sync between the local mirror and the EVIL PET card. Preview Changes scans
/// both sides and writes nothing; Sync applies only the non-destructive actions plus the ones the
/// user ticked, and the conflicts the user resolved.
@MainActor
final class CardSyncModel: ObservableObject {
    static let shared = CardSyncModel()

    enum Phase: Equatable {
        case noCard, idle, scanning, preview, applying, finished
        case failed(String)
    }

    @Published private(set) var phase: Phase = .noCard
    @Published private(set) var plan: SyncPlan?
    @Published private(set) var report: SyncReport?
    @Published private(set) var lastSuccessfulSync: Date?
    /// IDs of destructive actions the user ticked.
    @Published var confirmed: Set<String> = []
    @Published var resolutions: [String: SyncResolution] = [:]
    @Published var mirror: URL {
        didSet {
            UserDefaults.standard.set(mirror.path, forKey: CardSyncDefaults.mirrorKey)
            loadBaseline()
            reset()
        }
    }
    @Published var previewOnInsert: Bool {
        didSet { UserDefaults.standard.set(previewOnInsert, forKey: CardSyncDefaults.previewOnInsertKey) }
    }
    /// Off by default: even additions wait for Sync until the user opts in.
    @Published var copyAdditionsOnInsert: Bool {
        didSet { UserDefaults.standard.set(copyAdditionsOnInsert, forKey: CardSyncDefaults.copyAdditionsOnInsertKey) }
    }

    private(set) var card: StorageDescription?
    private let store = SyncStore.standard
    private var baseline = SyncBaseline()
    private var cardWatch: AnyCancellable?

    private init() {
        let defaults = UserDefaults.standard
        mirror = defaults.string(forKey: CardSyncDefaults.mirrorKey).map { URL(fileURLWithPath: $0, isDirectory: true) } ?? CardSyncDefaults.mirror
        previewOnInsert = defaults.object(forKey: CardSyncDefaults.previewOnInsertKey) as? Bool ?? true
        copyAdditionsOnInsert = defaults.bool(forKey: CardSyncDefaults.copyAdditionsOnInsertKey)
        cardWatch = CardMonitor.shared.$disks
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.followCard() }
    }

    var isBusy: Bool { phase == .scanning || phase == .applying }

    /// Destructive actions are applied only when ticked; the rest always.
    func willApply(_ action: SyncAction) -> Bool { !action.needsConfirmation || confirmed.contains(action.id) }

    // MARK: Card lifecycle

    private func followCard() {
        let current = CardMonitor.shared.card.flatMap { $0.volumePath == nil || $0.volumeUUID == nil ? nil : $0 }
        guard current?.volumeUUID != card?.volumeUUID || current?.volumePath != card?.volumePath else { return }
        card = current
        reset()
        guard current != nil else { phase = .noCard; return }
        loadBaseline()
        phase = .idle
        if previewOnInsert { preview(applyingAdditions: copyAdditionsOnInsert) }
    }

    /// One baseline per card and mirror folder: a different mirror starts from a first sync, so
    /// nothing in it can look deleted.
    private var storeKey: String? {
        guard let uuid = card?.volumeUUID else { return nil }
        let folder = SHA256.hash(data: Data(mirror.standardizedFileURL.path.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
        return "\(uuid)_\(folder)"
    }

    private func loadBaseline() {
        baseline = storeKey.flatMap { try? store.load(card: $0) } ?? SyncBaseline()
        lastSuccessfulSync = baseline.lastSuccessfulSync
    }

    private func reset() {
        plan = nil
        report = nil
        confirmed = []
        resolutions = [:]
        if !isBusy { phase = card == nil ? .noCard : .idle }
    }

    // MARK: Preview Changes

    /// Scans both sides and plans. Writes nothing, unless `applyingAdditions` asks to copy the
    /// non-destructive actions (new files and folders) straight away.
    func preview(applyingAdditions: Bool = false) {
        guard let volume = card?.volumePath, !isBusy else { return }
        guard FileManager.default.fileExists(atPath: mirror.path) else {
            phase = .failed("The local mirror folder “\(mirror.path)” does not exist.")
            return
        }
        phase = .scanning
        report = nil
        let (mirror, baseline) = (mirror, baseline)
        Task.detached(priority: .userInitiated) {
            do {
                let plan = SyncReferences.annotate(
                    SyncPlanner.plan(baseline: baseline,
                                     mac: try SyncScanner.scan(mirror, side: .mac, baseline: baseline),
                                     card: try SyncScanner.scan(volume, side: .card, baseline: baseline)),
                    read: SyncReferences.diskReader(mac: mirror, card: volume))
                await MainActor.run { self.show(plan, applyingAdditions: applyingAdditions) }
            } catch {
                await MainActor.run { self.phase = .failed("Scan failed: \(error.localizedDescription)") }
            }
        }
    }

    private func show(_ plan: SyncPlan, applyingAdditions: Bool) {
        self.plan = plan
        confirmed = []
        resolutions = [:]
        phase = .preview
        if plan.isInSync {
            if let key = storeKey { record(baseline.updated(mac: plan.mac, card: plan.card, at: Date()), succeeded: true, key: key) }
            phase = .finished
        } else if applyingAdditions, plan.actions.contains(where: { !$0.needsConfirmation }) {
            sync()
        }
    }

    // MARK: Sync

    /// Applies the non-destructive actions, the ticked destructive ones and the resolved conflicts.
    func sync() {
        guard let plan, let volume = card?.volumePath, let key = storeKey, phase == .preview else { return }
        let chosen = plan.actions.filter(willApply) + plan.conflicts.flatMap { conflict in
            SyncPlanner.actions(resolving: conflict, with: resolutions[conflict.id] ?? .skip)
        }
        guard !chosen.isEmpty else { return }
        phase = .applying
        let (mirror, baseline) = (mirror, baseline)
        Task.detached(priority: .userInitiated) {
            let guardian = CardEjectGuard(volume: volume)
            let applier = SyncApplier(mac: mirror, card: volume, backups: CardSyncDefaults.backups,
                                      isCardAvailable: { guardian.isAvailable })
            let report = applier.apply(chosen, from: plan)
            let after = Self.rescanned(mirror: mirror, volume: volume, baseline: baseline)
            await MainActor.run { self.finish(report, after: after, key: key) }
        }
    }

    private nonisolated static func rescanned(mirror: URL, volume: URL, baseline: SyncBaseline) -> (SyncListing, SyncListing)? {
        guard let mac = try? SyncScanner.scan(mirror, side: .mac, baseline: baseline),
              let card = try? SyncScanner.scan(volume, side: .card, baseline: baseline) else { return nil }
        return (mac, card)
    }

    private func finish(_ report: SyncReport, after: (SyncListing, SyncListing)?, key: String) {
        self.report = report
        plan = nil
        if let (mac, card) = after { record(baseline.updated(mac: mac, card: card, at: Date()), succeeded: report.succeeded, key: key) }
        phase = report.succeeded ? .finished : .failed(report.stopped ?? "\(report.failed.count) action(s) failed — see below.")
        CardBrowserModel.shared.rescan()
    }

    /// Saves what both sides agree on; the last-sync date moves only on success.
    private func record(_ next: SyncBaseline, succeeded: Bool, key: String) {
        var next = next
        if !succeeded { next.lastSuccessfulSync = baseline.lastSuccessfulSync }
        baseline = next
        lastSuccessfulSync = next.lastSuccessfulSync
        do { try store.save(next, card: key) } catch { phase = .failed("Could not save sync state: \(error.localizedDescription)") }
    }

    // MARK: Folders

    func chooseMirror() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = mirror
        panel.prompt = "Use as Mirror"
        if panel.runModal() == .OK, let url = panel.url { mirror = url }
    }

    func revealBackups() {
        let folder = report?.backupFolder ?? CardSyncDefaults.backups
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }
}
