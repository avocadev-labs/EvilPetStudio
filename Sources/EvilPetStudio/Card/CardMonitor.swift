import DiskArbitration
import EvilPetCore
import Foundation

/// Watches storage with Disk Arbitration (appear, disappear, mount / unmount) and keeps the EVIL PET
/// card association: a volume named EVILPET (any case or spacing) is associated automatically and
/// then remembered by its volume UUID. Started at launch, so it runs with the editor closed. Only
/// disk descriptions and capacity figures are read here; the Sample Browser does the file work.
@MainActor
final class CardMonitor: ObservableObject {
    static let shared = CardMonitor()

    /// Every disk seen, by BSD name, with its current description.
    @Published private(set) var disks: [String: StorageDescription] = [:]
    /// The remembered association (UUID first, name as fallback), saved between launches.
    @Published private(set) var association: CardAssociationState = CardMonitor.loadAssociation() {
        didSet { Self.saveAssociation(association) }
    }

    private static let associationKey = "cardAssociation.v1"

    private var session: DASession?

    private init() {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return }
        self.session = session
        let context = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, { disk, context in
            CardMonitor.from(context)?.update(disk)
        }, context)
        DARegisterDiskDisappearedCallback(session, nil, { disk, context in
            guard let name = DADiskGetBSDName(disk) else { return }
            CardMonitor.from(context)?.remove(String(cString: name))
        }, context)
        let watch = [kDADiskDescriptionVolumePathKey] as CFArray
        DARegisterDiskDescriptionChangedCallback(session, nil, watch, { disk, _, context in
            CardMonitor.from(context)?.update(disk)
        }, context)
        DASessionSetDispatchQueue(session, .main)
    }

    /// What the slot shows right now.
    var resolution: CardResolution { CardAssociation.resolve(Array(disks.values), saved: association) }

    /// The associated, mounted card, if any.
    var card: StorageDescription? {
        if case .associated(let card, _) = resolution { return card }
        return nil
    }

    /// The user picks a volume (also to resolve several EVILPET cards).
    func choose(_ volume: StorageDescription) {
        association = CardAssociation.associating(volume, in: association, byUser: true)
    }

    /// Forgets the card and stops associating it automatically. Nothing is done to the card.
    func unassign() { association = CardAssociation.unassigning(association) }

    /// Back to automatic: any EVILPET card, including previously unassigned ones.
    func resetToAutomatic() { association = CardAssociationState() }

    /// Records a new automatic association by UUID, so a later rename still finds the card.
    private func rememberAutomaticAssociation() {
        if case .associated(let card, remembered: false) = resolution {
            association = CardAssociation.associating(card, in: association, byUser: false)
        }
    }

    private static func loadAssociation() -> CardAssociationState {
        guard let data = UserDefaults.standard.data(forKey: associationKey),
              let saved = try? JSONDecoder().decode(CardAssociationState.self, from: data) else { return CardAssociationState() }
        return saved
    }

    private static func saveAssociation(_ state: CardAssociationState) {
        if let data = try? JSONEncoder().encode(state) { UserDefaults.standard.set(data, forKey: associationKey) }
    }

    /// Mounted external volumes the user may pick by hand.
    var selectableVolumes: [StorageDescription] {
        disks.values.filter { $0.volumePath != nil && !$0.isInternal && $0.volumeName != nil }.sorted { $0.bsdName < $1.bsdName }
    }

    /// Total and free bytes of a mounted volume (file-system metadata only).
    func capacity(of disk: StorageDescription) -> (total: Int64, available: Int64)? {
        guard let url = disk.volumePath,
              let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
              let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacity else { return nil }
        return (Int64(total), Int64(available))
    }

    private nonisolated static func from(_ context: UnsafeMutableRawPointer?) -> CardMonitor? {
        guard let context else { return nil }
        return MainActor.assumeIsolated { Unmanaged<CardMonitor>.fromOpaque(context).takeUnretainedValue() }
    }

    private func update(_ disk: DADisk) {
        guard let name = DADiskGetBSDName(disk),
              let info = DADiskCopyDescription(disk) as? [CFString: Any] else { return }
        disks[String(cString: name)] = StorageDescription(
            bsdName: String(cString: name),
            volumeName: info[kDADiskDescriptionVolumeNameKey] as? String,
            volumePath: info[kDADiskDescriptionVolumePathKey] as? URL,
            deviceProtocol: info[kDADiskDescriptionDeviceProtocolKey] as? String,
            deviceModel: (info[kDADiskDescriptionDeviceModelKey] as? String)?.trimmingCharacters(in: .whitespaces),
            mediaName: info[kDADiskDescriptionMediaNameKey] as? String,
            isInternal: info[kDADiskDescriptionDeviceInternalKey] as? Bool ?? false,
            isRemovable: info[kDADiskDescriptionMediaRemovableKey] as? Bool ?? false,
            isEjectable: info[kDADiskDescriptionMediaEjectableKey] as? Bool ?? false,
            mediaSize: (info[kDADiskDescriptionMediaSizeKey] as? NSNumber)?.int64Value,
            volumeUUID: Self.uuidString(info[kDADiskDescriptionVolumeUUIDKey]))
        rememberAutomaticAssociation()
    }

    private func remove(_ bsdName: String) { disks[bsdName] = nil }

    /// The volume UUID as a string; nil when the description has none (or not a CFUUID).
    private static func uuidString(_ value: Any?) -> String? {
        guard let value, CFGetTypeID(value as CFTypeRef) == CFUUIDGetTypeID() else { return nil }
        return CFUUIDCreateString(nil, (value as! CFUUID)) as String
    }
}
