import AppKit
import EvilPetCore
import SwiftUI

@main
struct EvilPetStudioApp: App {
    /// Scene id of the single editor window; reused so the window is never duplicated.
    static let editorWindowID = "editor"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private var controller: StudioController { appDelegate.controller }

    var body: some Scene {
        Window("EVIL PET Studio", id: Self.editorWindowID) {
            RootView()
                .environmentObject(controller)
                // Small floor only: RootView sizes the window to the current tab (the Panel tab hugs the panel).
                .frame(minWidth: 480, minHeight: 360)
        }
        .defaultSize(width: 924, height: 760)
        .windowResizability(.contentMinSize)
        .commands { StudioCommands(controller: controller) }

        Window("MIDI Diagnostics", id: DiagnosticsWindow.id) {
            DiagnosticsWindow().environmentObject(controller)
                .frame(minWidth: 980, minHeight: 640)
        }

        Window("EVIL PET Card", id: CardBrowserWindow.id) {
            CardBrowserView(expanded: true).frame(minWidth: 780, minHeight: 520)
        }
        .defaultSize(width: 980, height: 640)
        // The EVLPT menu-bar item is an AppKit status item (AppDelegate): one click opens this editor.
    }
}

/// Keyboard shortcuts for the panel keys.
struct StudioCommands: Commands {
    let controller: StudioController
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // Hand SwiftUI's own window opener to the EVLPT status item, so a click can reopen the
        // single editor window after it was closed (never a duplicate).
        let _ = AppDelegate.registerEditorOpener { openWindow(id: EvilPetStudioApp.editorWindowID) }
        let _ = CardBrowserWindow.registerOpener { openWindow(id: CardBrowserWindow.id) }
        CommandMenu("Device") {
            Button("MIDI Diagnostics…") { openWindow(id: DiagnosticsWindow.id) }.keyboardShortcut("d", modifiers: [.command, .option])
            Button("EVIL PET Card…") { openWindow(id: CardBrowserWindow.id) }.keyboardShortcut("k", modifiers: [.command, .option])
            Divider()
            Button("Toggle SHIFT Layer") { controller.shiftLatched.toggle() }.keyboardShortcut("s", modifiers: [.command, .option])
            Button("Next LFO") { controller.cycleLFO() }.keyboardShortcut("l", modifiers: [.command, .option])
            Button("Toggle Record (CC69)") { controller.toggleRecord() }.keyboardShortcut("r", modifiers: [.command, .option])
            Divider()
            Button("Identify EVIL PET Port") { controller.identifyEvilPet() }.keyboardShortcut("i", modifiers: [.command, .option])
            Button("Learn PLAY Message") { controller.beginLearnPlay() }
            Button("Run CC49 Position Test") { controller.runPositionTest() }.keyboardShortcut("t", modifiers: [.command, .option])
            Button("Send All Values") { controller.sendAllValues() }
            Button("Panic (All Notes/Sound Off)") { controller.panic() }.keyboardShortcut(".", modifiers: [.command])
        }
    }
}
