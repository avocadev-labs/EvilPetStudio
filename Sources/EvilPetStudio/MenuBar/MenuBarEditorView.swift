import EvilPetCore
import SwiftUI

/// The EVLPT popover's content: the same editor (tabs, hardware panel, OLED) as the full window,
/// sized compactly, with an "Open Full Editor" action in the tab bar's free corner.
struct MenuBarEditorView: View {
    /// Same content size as the RYTM popover in USB Instrument Monitor, so both device popovers match:
    /// width `OctaMetrics.width` (720) × height gridTop 86 + `RytmMetrics.gridHeight` 332 + `machineControlsHeight` 210 (628).
    static let size = CGSize(width: 720, height: 628)
    var initialPage: Page = .panel
    let openFullEditor: () -> Void

    var body: some View {
        RootView(initialPage: initialPage)
            .environment(\.compactChrome, true)
            .overlay(alignment: .topTrailing) {
                Button(action: openFullEditor) {
                    Image(systemName: "macwindow").font(.system(size: 13))
                }
                .buttonStyle(.borderless)
                .padding(.top, 7)
                .padding(.trailing, 10)
                .help("Open Full Editor — the normal EVIL PET Studio window")
                .accessibilityLabel("Open Full Editor")
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .background(Color(nsColor: .windowBackgroundColor))
    }
}
