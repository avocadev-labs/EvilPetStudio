import DiskArbitration
import Foundation
import os

/// Refuses to let the card unmount (Finder eject, the browser's EJECT, `diskutil`) while a sync is
/// writing, and tells the writer the moment the card is going or gone. A forced unmount or a
/// yanked card can't be refused; the applier then stops at its next availability check.
final class CardEjectGuard: @unchecked Sendable {
    private let session: DASession?
    private let volume: URL
    private let available = OSAllocatedUnfairLock(initialState: true)

    /// - Parameter volume: the card's mount point.
    init(volume: URL) {
        self.volume = volume.standardizedFileURL
        session = DASessionCreate(kCFAllocatorDefault)
        guard let session else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskUnmountApprovalCallback(session, nil, { disk, context in
            guard let context else { return nil }
            return Unmanaged<CardEjectGuard>.fromOpaque(context).takeUnretainedValue().approve(disk)
        }, context)
        DARegisterDiskDisappearedCallback(session, nil, { disk, context in
            guard let context else { return }
            Unmanaged<CardEjectGuard>.fromOpaque(context).takeUnretainedValue().noteGone(disk)
        }, context)
        DASessionSetDispatchQueue(session, DispatchQueue.global(qos: .userInitiated))
    }

    deinit {
        guard let session else { return }
        DASessionSetDispatchQueue(session, nil)
    }

    /// Safe to keep writing: not ejecting, still mounted.
    var isAvailable: Bool {
        available.withLock { $0 } && FileManager.default.fileExists(atPath: volume.path)
    }

    private func isCard(_ disk: DADisk) -> Bool {
        let info = DADiskCopyDescription(disk) as? [CFString: Any]
        return (info?[kDADiskDescriptionVolumePathKey] as? URL)?.standardizedFileURL == volume
    }

    private func approve(_ disk: DADisk) -> Unmanaged<DADissenter>? {
        guard isCard(disk) else { return nil }
        let dissenter = DADissenterCreate(kCFAllocatorDefault, DAReturn(kDAReturnBusy),
                                          "CLOUDY.WAV is syncing the EVIL PET card. Wait for it to finish, then eject." as CFString)
        return Unmanaged.passRetained(dissenter)
    }

    private func noteGone(_ disk: DADisk) {
        if isCard(disk) { available.withLock { $0 = false } }
    }
}
