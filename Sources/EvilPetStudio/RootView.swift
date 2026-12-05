import EvilPetCore
import SwiftUI

/// Editor window: compact tab bar, the always-visible MIDI status strip, then the page.
struct RootView: View {
    @EnvironmentObject private var controller: StudioController
    @State private var page: Page
    /// A short, self-dismissing note for genuine hardware problems (adapter lost, CoreMIDI error).
    @State private var notice: String?
    @Environment(\.compactChrome) private var compact
    @State private var tabBarHeight: CGFloat = 0
    @State private var panelPageSize: CGSize = .zero

    /// - Parameter initialPage: the tab shown first (the popover snapshot renders each tab this way).
    init(initialPage: Page = .panel) { _page = State(initialValue: initialPage) }

    var body: some View {
        VStack(spacing: 0) {
            TabBar(selection: $page) {
                if page == .panel && !compact { ValueOriginLegend() }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabBarHeight = $0 }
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
        .onPreferenceChange(PanelPageSizeKey.self) { panelPageSize = $0 }
        // The popover keeps its fixed size; only the editor window follows the tab.
        .background { if !compact { WindowSizeFitter(request: sizeRequest) } }
        .overlay(alignment: .bottom) { noticeView }
        // A firmware update dropped anywhere in the editor goes to the card (the slot is a small target).
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            CardFileList.loadURLs(providers) { CardBrowserWindow.installFirmware(from: $0) }
            return true
        }
        .onChange(of: controller.presence.state) { old, new in
            if new == .disconnected, old != .disconnected { show("MIDI adapter disconnected — it reconnects automatically when plugged back in.") }
        }
        .onChange(of: controller.transportError) { _, error in
            if let error { show(error) }
        }
        .background(WindowActivationMonitor(controller: controller) { index in
            page = Page.allCases[index]
        })
        .sheet(isPresented: $controller.settingsMenuOpen) {
            SettingsMenuView().environmentObject(controller)
        }
    }
}

extension RootView {
    /// Window content size for the current tab: hug the panel on the Panel tab, else a minimum.
    fileprivate var sizeRequest: ContentSizeRequest {
        let chrome = tabBarHeight + 1 // + divider
        if page == .panel {
            guard panelPageSize != .zero, tabBarHeight > 0 else { return ContentSizeRequest() }
            return ContentSizeRequest(exact: CGSize(width: panelPageSize.width, height: panelPageSize.height + chrome))
        }
        let minimum = page.minimumContentSize
        return ContentSizeRequest(minimum: CGSize(width: minimum.width, height: minimum.height + chrome))
    }

    /// Unobtrusive bottom note; disappears by itself, or opens the MIDI tab on click.
    @ViewBuilder fileprivate var noticeView: some View {
        if let notice {
            Button { page = .midi; self.notice = nil } label: {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Open the MIDI tab")
            .padding(.bottom, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    fileprivate func show(_ text: String) {
        withAnimation { notice = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if notice == text { withAnimation { notice = nil } }
        }
    }
}

/// Window-level input: makes the first click on an inactive window land on the control under the
/// pointer, routes scroll to the hovered knob, and tracks the LEFT Shift key (right Shift is ignored), which holds the
/// SHIFT layer momentarily (OR-ed with the on-screen SHIFT latch).
struct WindowActivationMonitor: NSViewRepresentable {
    let controller: StudioController
    /// Q W E T Y selects a top tab (see `EditorShortcut`); R is RESYNC; SPACE toggles PLAY.
    let selectTab: (Int) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // Left Shift momentarily holds the SHIFT layer (OR-ed with the virtual latch).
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
        // Back in the app: take the left Shift state as it is now, so a key pressed or released
        // elsewhere never leaves the layer stuck.
        context.coordinator.activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            Self.syncShift(NSEvent.modifierFlags, controller)
        }
        // A click on an inactive window would otherwise only activate it and be swallowed,
        // so the first press on SHIFT/LFO SELECT/a knob appeared to do nothing.
        context.coordinator.clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            // Shift pressed before the app became active produced no flagsChanged; resync here.
            Self.syncShift(event.modifierFlags, controller)
            if let window = event.window, !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
            return event
        }
        // Q W E T Y switch tabs, R resyncs and SPACE toggles PLAY, only for keys aimed at this editor window (not the settings
        // sheet, the menu-bar popup or an open menu), never while typing or with ⌘ / ⌥ / ⌃.
        context.coordinator.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view] event in
            guard let window = view?.window, event.window === window, window.attachedSheet == nil else { return event }
            let flags = event.modifierFlags
            let typing = window.firstResponder is NSText
            guard let shortcut = EditorShortcut.action(keyCode: event.keyCode, command: flags.contains(.command),
                                                       option: flags.contains(.option), control: flags.contains(.control),
                                                       typing: typing) else { return event }
            // A held key is swallowed (no beep) and never repeats the action.
            if !event.isARepeat {
                MainActor.assumeIsolated {
                    switch shortcut {
                    case .tab(let index): selectTab(index)
                    case .resync: controller.resyncKeyStates()
                    case .play: controller.togglePlay()
                    }
                }
            }
            return nil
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

    /// Mirrors the LEFT Shift key into `shiftKeyHeld` (right Shift never counts), publishing only on change.
    private static func syncShift(_ flags: NSEvent.ModifierFlags, _ controller: StudioController) {
        let held = ShiftKeys.isLeftShiftHeld(flags.rawValue)
        MainActor.assumeIsolated {
            if controller.shiftKeyHeld != held { controller.shiftKeyHeld = held }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let clickMonitor = coordinator.clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let scrollMonitor = coordinator.scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        if let flagsMonitor = coordinator.flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        if let keyMonitor = coordinator.keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let resignObserver = coordinator.resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        if let activeObserver = coordinator.activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
    }

    final class Coordinator {
        var clickMonitor: Any?
        var scrollMonitor: Any?
        var flagsMonitor: Any?
        var keyMonitor: Any?
        var resignObserver: NSObjectProtocol?
        var activeObserver: NSObjectProtocol?
    }
}
