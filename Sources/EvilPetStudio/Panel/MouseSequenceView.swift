import AppKit
import SwiftUI

/// Raw left-mouse events from AppKit, for interactions that must act on mouseDown rather than wait
/// for a SwiftUI click or drag threshold. Offsets are in window points from the mouseDown location.
/// Right-clicks are not handled here: they travel up to SwiftUI, so a `.contextMenu` on this view works.
/// ⌘ going up is reported too, wherever the pointer is (and when the app loses focus, since
/// flagsChanged stops arriving then).
struct MouseSequenceView: NSViewRepresentable {
    enum Event {
        case down
        case dragged(CGSize)
        /// Offset from the press, and whether ⌘ is still held.
        case up(CGSize, command: Bool)
        case commandReleased
    }

    let onEvent: (Event) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onEvent = onEvent
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onEvent = onEvent
    }

    final class TrackingView: NSView {
        var onEvent: ((Event) -> Void)?
        private var origin: NSPoint?
        private var commandHeld = false
        private var flagsMonitor: Any?
        private var resignObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window == nil ? stopWatchingCommand() : startWatchingCommand()
        }

        private func startWatchingCommand() {
            guard flagsMonitor == nil else { return }
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.syncCommand(event.modifierFlags.contains(.command))
                return event
            }
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.syncCommand(false) }
            }
        }

        private func stopWatchingCommand() {
            if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
            if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
            flagsMonitor = nil
            resignObserver = nil
        }

        private func syncCommand(_ held: Bool) {
            defer { commandHeld = held }
            if commandHeld, !held { onEvent?(.commandReleased) }
        }

        // The press works even when the window is not yet key (popover, background window).
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            // Control-click is a right-click on macOS: leave it to the context menu.
            if event.modifierFlags.contains(.control) { return super.mouseDown(with: event) }
            origin = event.locationInWindow
            commandHeld = event.modifierFlags.contains(.command)
            onEvent?(.down)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let offset = offset(of: event) else { return }
            onEvent?(.dragged(offset))
        }

        override func mouseUp(with event: NSEvent) {
            guard let offset = offset(of: event) else { return }
            origin = nil
            commandHeld = event.modifierFlags.contains(.command)
            onEvent?(.up(offset, command: commandHeld))
        }

        /// Window points, y flipped to SwiftUI's downward axis.
        private func offset(of event: NSEvent) -> CGSize? {
            guard let origin else { return nil }
            return CGSize(width: event.locationInWindow.x - origin.x, height: origin.y - event.locationInWindow.y)
        }
    }
}
