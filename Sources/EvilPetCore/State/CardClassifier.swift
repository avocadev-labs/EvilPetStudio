import Foundation

/// What macOS reports about one disk, taken from its Disk Arbitration description (metadata only;
/// nothing on the disk is read).
public struct StorageDescription: Equatable, Sendable {
    public var bsdName: String
    public var volumeName: String?
    public var volumePath: URL?
    public var deviceProtocol: String?
    public var deviceModel: String?
    public var mediaName: String?
    public var isInternal: Bool
    public var isRemovable: Bool
    public var isEjectable: Bool
    public var mediaSize: Int64?
    /// The file system's volume UUID: stable across mounts, readers and Macs (nil if it has none).
    public var volumeUUID: String?

    public init(bsdName: String, volumeName: String? = nil, volumePath: URL? = nil, deviceProtocol: String? = nil,
                deviceModel: String? = nil, mediaName: String? = nil, isInternal: Bool = false, isRemovable: Bool = false,
                isEjectable: Bool = false, mediaSize: Int64? = nil, volumeUUID: String? = nil) {
        self.volumeUUID = volumeUUID
        self.bsdName = bsdName
        self.volumeName = volumeName
        self.volumePath = volumePath
        self.deviceProtocol = deviceProtocol
        self.deviceModel = deviceModel
        self.mediaName = mediaName
        self.isInternal = isInternal
        self.isRemovable = isRemovable
        self.isEjectable = isEjectable
        self.mediaSize = mediaSize
    }
}

/// How sure the app is that a disk is an SD / microSD card.
public enum StorageKind: Equatable, Sendable {
    /// Built-in SD reader, or a card reader identified by its device / media name.
    case sdCard
    /// Removable / ejectable external media that could be a card in an unnamed reader: offered for
    /// manual selection, never shown as a card on its own.
    case ambiguous
    /// Internal disks, fixed external drives (USB SSDs, the UCX II DURec disk), disk images.
    case notACard
}

/// Classifies disks for the panel's card slot. Pure, so the rules are unit-tested.
public enum CardClassifier {
    private static let readerWords = ["SECURE DIGITAL", "SDXC", "SDHC", "MICROSD", "SD/MMC", "SD CARD", "CARD READER", "MMC"]

    /// - Parameter disk: the disk's description.
    /// - Returns: whether it is an SD card, possibly one, or certainly not.
    public static func classify(_ disk: StorageDescription) -> StorageKind {
        if disk.isInternal && disk.deviceProtocol?.uppercased() != "SECURE DIGITAL" { return .notACard }
        if disk.deviceProtocol?.uppercased().contains("VIRTUAL") == true { return .notACard }
        let names = [disk.deviceProtocol, disk.deviceModel, disk.mediaName].compactMap { $0?.uppercased() }
        if names.contains(where: { name in readerWords.contains { name.contains($0) } }) { return .sdCard }
        return disk.isRemovable && !disk.isInternal ? .ambiguous : .notACard
    }
}
