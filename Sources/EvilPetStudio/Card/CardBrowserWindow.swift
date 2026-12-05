import AppKit
import EvilPetCore

/// Opens the expanded Sample Browser window from anywhere, including the menu-bar popover, which
/// has no SwiftUI scene of its own (same pattern as the editor window opener).
enum CardBrowserWindow {
    static let id = "card-browser"
    private static var opener: (() -> Void)?

    static func registerOpener(_ open: @escaping () -> Void) { opener = open }

    static func open() {
        opener?()
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Installs the `.fw` among `urls` on the card and shows the result in this window.
    /// - Returns: false when `urls` holds no firmware file, so the caller can leave the drop alone.
    @MainActor @discardableResult
    static func installFirmware(from urls: [URL]) -> Bool {
        let firmware = urls.filter { FirmwareImage.isUpdateFile($0.lastPathComponent) }
        guard !firmware.isEmpty else { return false }
        CardBrowserModel.shared.installFirmware(firmware)
        open()
        return true
    }
}
