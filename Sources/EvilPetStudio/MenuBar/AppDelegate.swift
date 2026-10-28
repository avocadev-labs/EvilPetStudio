import AppKit
import Combine
import EvilPetCore
import IOKit.pwr_mgt

/// Owns the shared controller for the app's whole lifetime and manages behaviours that
/// outlive any window: keeping the process alive while the menu-bar item is present, and
/// an optional "prevent sleep while playing" power assertion.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = StudioController()
    private var cancellable: AnyCancellable?
    private var sleepAssertion: IOPMAssertionID = 0
    private var sleepHeld = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        cancellable = controller.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in MainActor.assumeIsolated { self?.updateSleepAssertion() } }
    }

    /// Closing the editor window must not quit the app: the menu-bar utility keeps running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { releaseSleepAssertion() }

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
