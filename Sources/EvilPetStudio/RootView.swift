import EvilPetCore
import SwiftUI

/// Top-level pages.
enum Page: String, CaseIterable, Identifiable {
    case panel = "Panel"
    case surface = "Control Surface"
    case favorites = "Favorites"
    case capabilities = "Capabilities"
    case monitor = "MIDI Monitor"
    case setup = "Setup & Diagnostics"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .panel: return "slider.horizontal.below.square.filled.and.square"
        case .surface: return "dial.medium"
        case .favorites: return "star"
        case .capabilities: return "checklist"
        case .monitor: return "waveform.path.ecg"
        case .setup: return "cable.connector"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var controller: StudioController
    @State private var page: Page = .panel

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { page in
                Label(page.rawValue, systemImage: page.symbol).tag(page)
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            VStack(spacing: 0) {
                ConnectionBar()
                Divider()
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(WindowActivationMonitor(controller: controller))
        .sheet(isPresented: $controller.settingsMenuOpen) {
            SettingsMenuView().environmentObject(controller)
        }
    }

    @ViewBuilder private var detail: some View {
        switch page {
        case .panel: PanelPage()
        case .surface: SurfacePage()
        case .favorites: FavoritesPage()
        case .capabilities: CapabilitiesPage()
        case .monitor: MonitorPage()
        case .setup: SetupPage()
        }
    }
}

/// Makes the first click on an inactive window land on the control under the pointer.
/// The keyboard Shift key is deliberately NOT bound to the SHIFT layer: the panel's on-screen
/// SHIFT button is the single source of truth. Shift stays a normal modifier (fine adjust, etc.).
struct WindowActivationMonitor: NSViewRepresentable {
    let controller: StudioController

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // Keyboard Shift momentarily holds the SHIFT layer (OR-ed with the virtual latch).
        context.coordinator.flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            let held = event.modifierFlags.contains(.shift)
            MainActor.assumeIsolated {
                if controller.shiftKeyHeld != held { controller.shiftKeyHeld = held }
            }
            return event
        }
        // A click on an inactive window would otherwise only activate it and be swallowed,
        // so the first press on SHIFT/LFO SELECT/a knob appeared to do nothing.
        context.coordinator.clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            if let window = event.window, !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
            return event
        }
        // Route scroll to the hovered knob/encoder; swallow it there so the panel does not scroll.
        context.coordinator.scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            let deltaY = event.scrollingDeltaY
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

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let clickMonitor = coordinator.clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let scrollMonitor = coordinator.scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        if let flagsMonitor = coordinator.flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
    }

    final class Coordinator {
        var clickMonitor: Any?
        var scrollMonitor: Any?
        var flagsMonitor: Any?
    }
}
