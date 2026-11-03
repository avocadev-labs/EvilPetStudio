@testable import EvilPetCore
import Testing

/// The card slot shows only real SD / microSD cards; other storage is never mistaken for one.
struct CardClassifierTests {
    @Test func builtInSDReaderIsACard() {
        let disk = StorageDescription(bsdName: "disk5", deviceProtocol: "Secure Digital", deviceModel: "SD Card Reader",
                                      isInternal: true, isRemovable: true, isEjectable: true)
        #expect(CardClassifier.classify(disk) == .sdCard)
    }

    @Test func usbCardReaderIsRecognisedByName() {
        let disk = StorageDescription(bsdName: "disk6", deviceProtocol: "USB", deviceModel: "Generic- SD/MMC/MS PRO",
                                      isRemovable: true, isEjectable: true)
        #expect(CardClassifier.classify(disk) == .sdCard)
    }

    @Test func fixedUSBSSDIsNotACard() {
        // The UCX II DURec SSD as macOS describes it.
        let disk = StorageDescription(bsdName: "disk4", volumeName: "DURec", deviceProtocol: "USB",
                                      deviceModel: "CT525MX300SSD1", isEjectable: true)
        #expect(CardClassifier.classify(disk) == .notACard)
    }

    @Test func internalDiskIsNotACard() {
        let disk = StorageDescription(bsdName: "disk0", deviceProtocol: "Apple Fabric", isInternal: true)
        #expect(CardClassifier.classify(disk) == .notACard)
    }

    @Test func diskImagesAreNotCards() {
        let disk = StorageDescription(bsdName: "disk9", deviceProtocol: "Virtual Interface", isRemovable: true, isEjectable: true)
        #expect(CardClassifier.classify(disk) == .notACard)
    }

    @Test func unnamedRemovableMediaIsOnlyAmbiguous() {
        let disk = StorageDescription(bsdName: "disk7", deviceProtocol: "USB", deviceModel: "Mass Storage Device",
                                      isRemovable: true, isEjectable: true)
        #expect(CardClassifier.classify(disk) == .ambiguous, "offered for manual selection, not shown as a card")
    }
}
