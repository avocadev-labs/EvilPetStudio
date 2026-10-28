import SwiftUI

/// Large keycap (RECORD, BYPASS, SHIFT, PLAY) with an LED window.
struct Keycap: View {
    let title: String
    var subtitle: String?
    var cap: Color = Theme.keycap
    var ledColor: Color = Theme.ledWhite
    var lit = false
    /// LED brightness when lit: 1 for a confirmed state, lower for a requested-only state.
    var ledLevel: Double = 1
    var enabled = true
    var help: String
    /// Called with true on press and false on release.
    let onPress: (Bool) -> Void

    @State private var pressed = false

    var body: some View {
        VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [cap.opacity(0.95), cap.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.black.opacity(0.35), lineWidth: 1))
                .overlay(alignment: .top) {
                    Capsule().fill(lit ? ledColor.opacity(ledLevel) : Color.black.opacity(0.35))
                        .shadow(color: lit ? ledColor.opacity(ledLevel) : .clear, radius: 6 * ledLevel)
                        .frame(width: 26, height: 6).padding(.top, 12)
                }
                .shadow(color: .black.opacity(pressed ? 0.1 : 0.4), radius: pressed ? 1 : 4, y: pressed ? 1 : 3)
                .offset(y: pressed ? 2 : 0)
                .frame(width: 74, height: 60)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard enabled, !pressed else { return }
                        pressed = true
                        onPress(true)
                    }
                    .onEnded { _ in
                        guard pressed else { return }
                        pressed = false
                        onPress(false)
                    })
            PanelLabel(primary: title, secondary: subtitle)
        }
        .opacity(enabled ? 1 : 0.45)
        .help(help)
    }
}

/// Small square function key (CLEAR, RANDOM, LFO ASSIGN, LFO SELECT).
struct FunctionKey: View {
    let title: String
    let subtitle: String
    var glow: Color = Theme.ledPink
    var enabled: Bool
    var help: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            PanelLabel(primary: title, secondary: subtitle)
            Button(action: action) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.78)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(enabled ? glow.opacity(0.8) : .black.opacity(0.4), lineWidth: 2))
                    .shadow(color: enabled ? glow.opacity(0.5) : .clear, radius: 4)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
        }
        .opacity(enabled ? 1 : 0.5)
        .help(help)
    }
}

/// Panel legend in the hardware style: bold italic name plus "/secondary*".
struct PanelLabel: View {
    let primary: String
    var secondary: String?
    var highlightSecondary = false

    var body: some View {
        (Text(primary).font(.system(size: 13, weight: .heavy).italic())
            .foregroundColor(highlightSecondary ? Theme.ink.opacity(0.45) : Theme.ink)
         + Text(secondary ?? "").font(.system(size: 11, weight: highlightSecondary ? .heavy : .medium).italic())
            .foregroundColor(highlightSecondary ? Theme.ledRed : Theme.ink.opacity(0.8)))
            .lineLimit(1)
            .fixedSize()
    }
}
