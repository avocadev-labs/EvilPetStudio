import AppKit
import EvilPetCore
import SwiftUI

@main
struct EvilPetStudioApp: App {
    @StateObject private var controller = StudioController()

    var body: some Scene {
        WindowGroup("EVIL PET Studio") {
            RootView()
                .environmentObject(controller)
                .frame(minWidth: 1180, minHeight: 760)
        }
        .windowResizability(.contentMinSize)
        .commands { StudioCommands(controller: controller) }
    }
}

/// Keyboard shortcuts for the panel keys.
struct StudioCommands: Commands {
    let controller: StudioController

    var body: some Commands {
        CommandMenu("Device") {
            Button("Toggle SHIFT Layer") { controller.shiftActive.toggle() }.keyboardShortcut("s", modifiers: [.command, .option])
            Button("Next LFO") { controller.cycleLFO() }.keyboardShortcut("l", modifiers: [.command, .option])
            Button("Toggle Record (CC69)") { controller.toggleRecord() }.keyboardShortcut("r", modifiers: [.command, .option])
            Divider()
            Button("Identify EVIL PET Port") { controller.identifyEvilPet() }.keyboardShortcut("i", modifiers: [.command, .option])
            Button("Run CC49 Position Test") { controller.runPositionTest() }.keyboardShortcut("t", modifiers: [.command, .option])
            Button("Send All Values") { controller.sendAllValues() }
            Button("Panic (All Notes/Sound Off)") { controller.panic() }.keyboardShortcut(".", modifiers: [.command])
        }
    }
}
