import Foundation

/// Which Mac volume the editor treats as the EVIL PET's SD card. Saved between launches.
/// This only identifies the card on the Mac; it says nothing about the PET using it.
public struct CardAssociationState: Codable, Equatable, Sendable {
    /// Volume UUID of the associated card (stable identity), if it has one.
    public var uuid: String?
    /// Its name when associated (fallback identity for volumes without a UUID).
    public var name: String?
    /// The user chose it by hand (rather than by the EVILPET name).
    public var chosenByUser = false
    /// UUIDs the user unassigned: never associated automatically again.
    public var dismissed: [String] = []

    public init(uuid: String? = nil, name: String? = nil, chosenByUser: Bool = false, dismissed: [String] = []) {
        self.uuid = uuid
        self.name = name
        self.chosenByUser = chosenByUser
        self.dismissed = dismissed
    }
}

/// What the card slot shows.
public enum CardResolution: Equatable, Sendable {
    /// This volume is the card. `remembered` = matched by the saved identity (not a new association).
    case associated(StorageDescription, remembered: Bool)
    /// Several unassigned volumes are named EVILPET: the user must choose.
    case choose([StorageDescription])
    case none
}

/// Pure association rules, unit-tested.
public enum CardAssociation {
    /// The name that makes a card the EVIL PET's card automatically.
    public static let volumeName = "EVILPET"

    /// EVILPET in any letter case, with or without spaces, dashes, underscores or dots between the
    /// letters ("Evil Pet", "evil_pet", "EVIL-PET").
    public static func isEvilPetName(_ name: String?) -> Bool {
        guard let name else { return false }
        let letters = name.unicodeScalars.filter { !" -_.".unicodeScalars.contains($0) }
        return String(String.UnicodeScalarView(letters)).caseInsensitiveCompare(volumeName) == .orderedSame
    }

    /// - Parameters:
    ///   - volumes: every disk Disk Arbitration currently reports (only mounted ones count).
    ///   - saved: the remembered association.
    /// - Returns: the card, a choice to make, or none.
    public static func resolve(_ volumes: [StorageDescription], saved: CardAssociationState) -> CardResolution {
        let mounted = volumes.filter { $0.volumePath != nil }.sorted { $0.bsdName < $1.bsdName }
        if let uuid = saved.uuid, let card = mounted.first(where: { $0.volumeUUID == uuid }) {
            return .associated(card, remembered: true)
        }
        if saved.uuid == nil, let name = saved.name, let card = mounted.first(where: { $0.volumeName == name }) {
            return .associated(card, remembered: true)
        }
        let candidates = mounted.filter { volume in
            isEvilPetName(volume.volumeName) && !(volume.volumeUUID.map(saved.dismissed.contains) ?? false)
        }
        switch candidates.count {
        case 0: return .none
        case 1: return .associated(candidates[0], remembered: false)
        default: return .choose(candidates)
        }
    }

    /// The saved state after associating `volume` (automatically or by hand).
    public static func associating(_ volume: StorageDescription, in saved: CardAssociationState, byUser: Bool) -> CardAssociationState {
        var next = saved
        next.uuid = volume.volumeUUID
        next.name = volume.volumeName
        next.chosenByUser = byUser
        if let uuid = volume.volumeUUID { next.dismissed.removeAll { $0 == uuid } }
        return next
    }

    /// The saved state after the user unassigned the card: forgotten and not re-associated automatically.
    public static func unassigning(_ saved: CardAssociationState) -> CardAssociationState {
        var next = CardAssociationState(dismissed: saved.dismissed)
        if let uuid = saved.uuid, !next.dismissed.contains(uuid) { next.dismissed.append(uuid) }
        return next
    }
}
