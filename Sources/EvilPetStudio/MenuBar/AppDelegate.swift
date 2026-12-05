import AppKit
import Combine
import EvilPetCore
import IOKit.pwr_mgt
import SwiftUI

/// Owns the shared controller for the app's whole lifetime and manages behaviours that
/// outlive any window: the EVLPT menu-bar item (a click opens the compact editor popover, as the
/// RYTM / OCT items do), keeping the
/// process alive when the editor is closed, and an optional "prevent sleep while playing" assertion.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = StudioController()
    private var cancellable: AnyCancellable?
    private var sleepAssertion: IOPMAssertionID = 0
    private var sleepHeld = false
    private var statusItem: NSStatusItem?
    /// The compact editor popover; created once so its tab and scroll state survive closing.
    private var popover: NSPopover?
    /// EVIL PET Link: Evil Pet Studio VST3 instances mirror and drive this app's panel.
    private var link: LinkServer?
    /// SwiftUI's `openWindow` for the editor scene, registered by `StudioCommands`.
    private static var openEditorWindow: (() -> Void)?

    static func registerEditorOpener(_ open: @escaping () -> Void) { openEditorWindow = open }

    /// A `.fw` dropped on the Dock icon or opened with the app goes to the card.
    func application(_ application: NSApplication, open urls: [URL]) {
        CardBrowserWindow.installFirmware(from: urls)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let directory = PopoverSnapshot.requestedDirectory {
            PopoverSnapshot.render(to: directory, controller: controller)
            NSApp.terminate(nil)
            return
        }
        installStatusItem()
        _ = CardMonitor.shared  // EVILPET card detection runs from launch, with or without the editor
        _ = CardSyncModel.shared  // CLOUDY.WAV previews (never writes) when the card is inserted
        link = LinkServer(controller: controller) { [weak self] in self?.showEditor() }
        link?.start()
        cancellable = controller.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in MainActor.assumeIsolated { self?.updateSleepAssertion() } }
    }

    /// The EVLPT item: the E badge only; the badge identifies the app and the name cost menu-bar space.
    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = MenuBarIcon.image(size: 15)
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "EVIL PET Studio — right-click for options"
            button.setAccessibilityLabel("EVLPT")
        }
        // The system persists the item's visibility under this name across launches.
        item.autosaveName = "EvilPetStudio.EVLPT"
        statusItem = item
    }

    /// Shows the compact editor under the EVLPT item, like the RYTM / OCT popovers: transient, so a
    /// click outside closes it; the app, MIDI and the controller keep running. Right-click opens
    /// the item menu instead.
    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp { showItemMenu(from: sender); return }
        if let popover, popover.isShown { popover.performClose(nil); return }
        let popover = self.popover ?? makePopover()
        self.popover = popover
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// Right-click menu: open the editor, choose whether EVLPT stays in the menu bar, quit.
    private func showItemMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        menu.addItem(menuItem("Open Editor", #selector(showEditor)))
        menu.addItem(.separator())
        let visibility = menuItem("Show in Menu Bar", #selector(hideStatusItem))
        visibility.state = .on
        menu.addItem(visibility)
        let hint = NSMenuItem(title: "Click the Dock icon to bring it back", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)
        menu.addItem(.separator())
        menu.addItem(menuItem("Quit EVIL PET Studio", #selector(NSApplication.terminate(_:)), target: NSApp))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    private func menuItem(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target ?? self
        return item
    }

    @objc private func hideStatusItem() {
        popover?.performClose(nil)
        statusItem?.isVisible = false
    }

    /// Reopening the app (Dock icon, Finder, Spotlight) brings back a hidden EVLPT item; the
    /// default reopen behaviour (showing the editor) still runs.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusItem?.isVisible = true
        return true
    }

    private func makePopover() -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentSize = MenuBarEditorView.size
        let content = MenuBarEditorView { [weak self] in
            self?.popover?.performClose(nil)
            self?.showEditor()
        }
        popover.contentViewController = NSHostingController(rootView: content.environmentObject(controller))
        return popover
    }

    /// Brings the single editor window to the front: restores it when minimised or hidden, and
    /// reopens it (on the Panel tab) when it was closed. An open editor keeps its current tab.
    @objc private func showEditor() {
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let window = Self.editorWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            Self.openEditorWindow?()
        }
    }

    /// The editor's window, if SwiftUI currently has one (identifier = the scene id).
    private static var editorWindow: NSWindow? {
        NSApp.windows.first { window in
            window.identifier?.rawValue.hasPrefix(EvilPetStudioApp.editorWindowID) == true && (window.isVisible || window.isMiniaturized)
        }
    }

    /// Closing the editor window must not quit the app: the menu-bar utility keeps running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        link?.stop()
        releaseSleepAssertion()
    }

    /// Holds or releases the no-idle-sleep assertion to match the current setting and state.
    @MainActor
    private func updateSleepAssertion() {
        let wanted = controller.settings.preventSleepWhilePlaying && controller.playbackActive
        guard wanted != sleepHeld else { return }
        if wanted {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypeNoIdleSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "EVIL PET playing" as CFString,
                &id)
            if result == kIOReturnSuccess { sleepAssertion = id; sleepHeld = true }
        } else {
            releaseSleepAssertion()
        }
    }

    private func releaseSleepAssertion() {
        if sleepHeld { IOPMAssertionRelease(sleepAssertion); sleepHeld = false; sleepAssertion = 0 }
    }
}
