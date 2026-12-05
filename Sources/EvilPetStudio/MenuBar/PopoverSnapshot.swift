import AppKit
import EvilPetCore
import SwiftUI

/// `--render-popover <dir>`: renders every EVLPT popover tab offscreen at the popover's exact size to
/// `<dir>/popover-<tab>.png`, then quits. Layout check for the fixed-size popover without opening it.
@MainActor
enum PopoverSnapshot {
    static let flag = "--render-popover"

    /// The output folder when the app was launched with the flag, else nil.
    static var requestedDirectory: URL? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
    }

    /// Renders each tab to `directory` (one PNG per tab).
    /// - Parameters:
    ///   - directory: destination folder, created if missing.
    ///   - controller: the app's controller, injected as in the real popover.
    static func render(to directory: URL, controller: StudioController) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let size = MenuBarEditorView.size
        for page in Page.allCases {
            let name = page.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")
            write(MenuBarEditorView(initialPage: page) {}, size: size, controller: controller, to: directory, name: name)
        }
        // MIDI › Diagnostics sits behind a segmented control: render it at the space the tab leaves it.
        write(DiagnosticsWindow().environment(\.compactChrome, true).background(Color(nsColor: .windowBackgroundColor)), size: CGSize(width: size.width, height: 420),
              controller: controller, to: directory, name: "midi-diagnostics")
    }

    private static func write<Content: View>(_ view: Content, size: CGSize, controller: StudioController, to directory: URL, name: String) {
        let frame = NSRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: view.environmentObject(controller))
        host.frame = frame
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        // Let SwiftUI lay out (and NSTableView/onGeometryChange settle) before capturing.
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("popover-\(name).png"))
    }
}
