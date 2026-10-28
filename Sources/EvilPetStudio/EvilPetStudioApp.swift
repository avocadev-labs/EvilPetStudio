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
                .frame(minWidth: 1180, minHeight: 760)
        }
        .windowResizability(.contentMinSize)
        .commands { StudioCommands(controller: controller) }

        Window("MIDI Diagnostics", id: DiagnosticsWindow.id) {
            DiagnosticsWindow().environmentObject(controller)
        }

        MenuBarExtra {
            MenuBarContentView(controller: controller)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}

/// Keyboard shortcuts for the panel keys.
struct StudioCommands: Commands {
    let controller: StudioController
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Device") {
            Button("MIDI Diagnostics…") { openWindow(id: DiagnosticsWindow.id) }.keyboardShortcut("d", modifiers: [.command, .option])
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
