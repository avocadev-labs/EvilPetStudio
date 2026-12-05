@testable import EvilPetCore
import Foundation
import Testing

/// Automatic EVILPET card association.
struct CardAssociationTests {
    private func volume(_ bsd: String, _ name: String?, uuid: String?, mounted: Bool = true) -> StorageDescription {
        StorageDescription(bsdName: bsd, volumeName: name, volumePath: mounted ? URL(fileURLWithPath: "/Volumes/\(name ?? bsd)") : nil,
                           deviceProtocol: "USB", isRemovable: true, isEjectable: true, volumeUUID: uuid)
    }

    @Test func oneEVILPETVolumeIsAssociatedAutomaticallyAnyCase() {
        let card = volume("disk5s1", "EvilPet", uuid: "A")
        #expect(CardAssociation.resolve([volume("disk4s1", "DURec", uuid: "D"), card], saved: .init()) == .associated(card, remembered: false))
    }

    @Test func otherNamesAreNeverAutomatic() {
        #expect(CardAssociation.resolve([volume("disk5s1", "EVIL PETS", uuid: "A"), volume("disk6s1", "DURec", uuid: "B")], saved: .init()) == .none)
    }

    @Test func spacingAndCaseVariantsAreEvilPetNames() {
        for name in ["EVILPET", "Evil Pet", "evil pet", "EVIL_PET", "Evil-Pet", " EVIL PET "] {
            #expect(CardAssociation.isEvilPetName(name), "\(name)")
        }
        for name in ["EVIL", "EVILPET2", "MY EVILPET", "DURec"] {
            #expect(!CardAssociation.isEvilPetName(name), "\(name)")
        }
    }

    @Test func unmountedOrRemovedCardShowsNoCard() {
        let saved = CardAssociationState(uuid: "A", name: "EVILPET")
        #expect(CardAssociation.resolve([volume("disk5s1", "EVILPET", uuid: "A", mounted: false)], saved: saved) == .none)
        #expect(CardAssociation.resolve([], saved: saved) == .none)
    }

    @Test func severalEVILPETVolumesAskTheUser() {
        let a = volume("disk5s1", "EVILPET", uuid: "A"), b = volume("disk6s1", "evilpet", uuid: "B")
        #expect(CardAssociation.resolve([a, b], saved: .init()) == .choose([a, b]))
    }

    @Test func rememberedUUIDWinsEvenAmongSeveral() {
        let a = volume("disk5s1", "EVILPET", uuid: "A"), b = volume("disk6s1", "EVILPET", uuid: "B")
        #expect(CardAssociation.resolve([a, b], saved: .init(uuid: "B", name: "EVILPET")) == .associated(b, remembered: true))
    }

    @Test func rememberedUUIDFollowsARename() {
        let renamed = volume("disk5s1", "SAMPLES", uuid: "A")
        #expect(CardAssociation.resolve([renamed], saved: .init(uuid: "A", name: "EVILPET")) == .associated(renamed, remembered: true))
    }

    @Test func associatingRemembersTheUUID() {
        let card = volume("disk5s1", "EVILPET", uuid: "A")
        let saved = CardAssociation.associating(card, in: .init(), byUser: false)
        #expect(saved.uuid == "A" && saved.name == "EVILPET" && !saved.chosenByUser)
    }

    @Test func manualChoiceOfAnyVolumeWorks() {
        let other = volume("disk7s1", "SAMPLES", uuid: "S")
        let saved = CardAssociation.associating(other, in: .init(), byUser: true)
        #expect(CardAssociation.resolve([other], saved: saved) == .associated(other, remembered: true))
    }

    @Test func unassignedCardIsNotReassociatedAutomatically() {
        let card = volume("disk5s1", "EVILPET", uuid: "A")
        let saved = CardAssociation.unassigning(.init(uuid: "A", name: "EVILPET"))
        #expect(saved.uuid == nil && saved.dismissed == ["A"])
        #expect(CardAssociation.resolve([card], saved: saved) == .none)
        let chosenAgain = CardAssociation.associating(card, in: saved, byUser: true)
        #expect(chosenAgain.dismissed.isEmpty, "choosing it by hand lifts the dismissal")
    }

    @Test func volumeWithoutUUIDFallsBackToItsName() {
        let card = volume("disk5s1", "EVILPET", uuid: nil)
        #expect(CardAssociation.resolve([card], saved: .init(uuid: nil, name: "EVILPET")) == .associated(card, remembered: true))
    }
}
