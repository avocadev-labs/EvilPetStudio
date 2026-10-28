import EvilPetCore
import SwiftUI

/// Editor window: compact tab bar, the always-visible MIDI status strip, then the page.
struct RootView: View {
    @EnvironmentObject private var controller: StudioController
    @State private var page: Page = .panel

    var body: some View {
        VStack(spacing: 0) {
            TabBar(selection: $page)
            Divider()
            ConnectionBar()
            Divider()
            KeepAliveStack(selection: page) { page in
                switch page {
                case .panel: PanelPage()
                case .surface: SurfacePage()
                case .favorites: FavoritesPage()
                case .capabilities: CapabilitiesPage()
                case .midi: MIDIPage()
                case .settings: SettingsPage()
                }
            }
        }
        .background(WindowActivationMonitor(controller: controller))
        .sheet(isPresented: $controller.settingsMenuOpen) {
            SettingsMenuView().environmentObject(controller)
        }
    }
}

/// Window-level input: makes the first click on an inactive window land on the control under the
/// pointer, routes scroll to the hovered knob, and tracks the keyboard Shift key, which holds the
/// SHIFT layer momentarily (OR-ed with the on-screen SHIFT latch).
struct WindowActivationMonitor: NSViewRepresentable {
    let controller: StudioController

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // Keyboard Shift momentarily holds the SHIFT layer (OR-ed with the virtual latch).
        context.coordinator.flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            Self.syncShift(event.modifierFlags, controller)
            return event
        }
        // flagsChanged is only delivered while the app is active: a Shift released elsewhere would
        // leave the layer stuck, so drop it whenever the app resigns active.
        context.coordinator.resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { if controller.shiftKeyHeld { controller.shiftKeyHeld = false } }
        }
        // A click on an inactive window would otherwise only activate it and be swallowed,
        // so the first press on SHIFT/LFO SELECT/a knob appeared to do nothing.
        context.coordinator.clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            // Shift pressed before the app became active produced no flagsChanged; resync here.
            Self.syncShift(event.modifierFlags, controller)
            if let window = event.window, !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
            return event
        }
        // Route scroll to the hovered knob/encoder; swallow it there so the panel does not scroll.
        context.coordinator.scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            Self.syncShift(event.modifierFlags, controller)
            // macOS turns Shift + mouse wheel into horizontal scroll; read it back as vertical so
            // Shift-held scrolling adjusts the SHIFT layer instead of doing nothing.
            let shift = event.modifierFlags.contains(.shift)
            let deltaY = event.scrollingDeltaY == 0 && shift ? event.scrollingDeltaX : event.scrollingDeltaY
            let precise = event.hasPreciseScrollingDeltas
            let option = event.modifierFlags.contains(.option)
            let consumed = MainActor.assumeIsolated {
                KnobScrollHub.shared.handle(deltaY: deltaY, precise: precise, optionDown: option)
            }
            return consumed ? nil : event
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    /// Mirrors the physical Shift key into `shiftKeyHeld`, publishing only on change.
    private static func syncShift(_ flags: NSEvent.ModifierFlags, _ controller: StudioController) {
        let held = flags.contains(.shift)
        MainActor.assumeIsolated {
            if controller.shiftKeyHeld != held { controller.shiftKeyHeld = held }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let clickMonitor = coordinator.clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let scrollMonitor = coordinator.scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        if let flagsMonitor = coordinator.flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        if let resignObserver = coordinator.resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
    }

    final class Coordinator {
        var clickMonitor: Any?
        var scrollMonitor: Any?
        var flagsMonitor: Any?
        var resignObserver: NSObjectProtocol?
    }
}
