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
        .background(ShiftKeyMonitor())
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

/// Holding ⇧ on the keyboard shows the SHIFT layer, like holding the panel's SHIFT key.
struct ShiftKeyMonitor: NSViewRepresentable {
    @EnvironmentObject private var controller: StudioController

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // A click on an inactive window would otherwise only activate it and be swallowed,
        // so the first press on SHIFT/LFO SELECT/a knob appeared to do nothing.
        context.coordinator.clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            if let window = event.window, !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
            return event
        }
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            let held = event.modifierFlags.contains(.shift)
            if held != context.coordinator.held {
                context.coordinator.held = held
                controller.shiftActive = held
            }
            return event
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        if let clickMonitor = coordinator.clickMonitor { NSEvent.removeMonitor(clickMonitor) }
    }

    final class Coordinator {
        var monitor: Any?
        var clickMonitor: Any?
        var held = false
    }
}
