import SwiftUI

/// The status-bar item content: the E logo followed by the "EVLPT" wordmark, shown together
/// directly in the menu bar. Connection, activity and playback indicators live in the dropdown.
struct MenuBarLabel: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(nsImage: MenuBarIcon.image(size: 15))
                .renderingMode(.template)
            Text("EVLPT")
                .font(.system(size: 13, weight: .medium))
        }
        .accessibilityLabel("EVLPT")
    }
}
