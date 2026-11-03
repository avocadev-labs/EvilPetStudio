import AppKit
import SwiftUI

/// What the visible tab asks of the editor window: an exact content size (the Panel tab, so the
/// window hugs the hardware panel) or only a minimum (list pages keep the size the user gave them).
struct ContentSizeRequest: Equatable {
    var exact: CGSize?
    var minimum: CGSize = .zero
}

/// The Panel tab's natural content size (panel at 1:1 plus its padding), reported by `PanelPage`.
struct PanelPageSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

extension Page {
    /// Smallest content area (below the tab bar) a non-Panel tab needs; the window grows to it on switch.
    var minimumContentSize: CGSize {
        switch self {
        case .panel: return .zero
        case .midi: return CGSize(width: 980, height: 600)
        case .surface, .favorites, .capabilities, .settings: return CGSize(width: 760, height: 520)
        }
    }
}

/// Resizes the hosting window to a `ContentSizeRequest` whenever the request changes (tab switch,
/// first layout). Keeps the top-left corner fixed and never touches a fullscreen or zoomed window,
/// so manual resizing, zoom and fullscreen behave as usual between tab switches.
struct WindowSizeFitter: NSViewRepresentable {
    let request: ContentSizeRequest

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard request != context.coordinator.applied else { return }
        let request = request
        // The window is attached only after the first layout pass.
        DispatchQueue.main.async {
            guard let window = nsView.window, Self.fit(window, to: request) else { return }
            context.coordinator.applied = request
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var applied: ContentSizeRequest?
    }

    /// Applies `request` to `window`; returns false when the window is not in a resizable state yet.
    @MainActor
    private static func fit(_ window: NSWindow, to request: ContentSizeRequest) -> Bool {
        guard window.styleMask.contains(.titled), !window.styleMask.contains(.fullScreen) else { return false }
        if window.isZoomed { return true }
        // SwiftUI windows extend content under the title bar; the layout rect excludes it.
        let current = window.contentLayoutRect.size
        var size = request.exact ?? CGSize(width: max(current.width, request.minimum.width),
                                           height: max(current.height, request.minimum.height))
        size = CGSize(width: max(size.width, window.contentMinSize.width), height: max(size.height, window.contentMinSize.height))
        guard abs(size.width - current.width) > 0.5 || abs(size.height - current.height) > 0.5 else { return true }
        var frame = window.frame
        frame.size = CGSize(width: frame.width + size.width - current.width, height: frame.height + size.height - current.height)
        frame.origin.y = window.frame.maxY - frame.height
        if let visible = window.screen?.visibleFrame {
            frame.size.width = min(frame.width, visible.width)
            frame.size.height = min(frame.height, visible.height)
            frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
            frame.origin.y = min(max(window.frame.maxY - frame.height, visible.minY), visible.maxY - frame.height)
        }
        window.setFrame(frame, display: true, animate: window.isVisible)
        return true
    }
}
