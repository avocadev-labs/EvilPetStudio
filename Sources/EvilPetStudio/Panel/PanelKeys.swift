import EvilPetCore
import SwiftUI

/// Cap colour of a large key; the actual colour comes from the panel palette.
enum KeycapStyle { case white, record }

/// Large keycap (RECORD, BYPASS, SHIFT, PLAY) with an LED window.
struct Keycap: View {
    let title: String
    var subtitle: String?
    var cap: KeycapStyle = .white
    var ledColor: Color = Theme.ledWhite
    var lit = false
    /// LED brightness when lit: 1 for a confirmed state, lower for a requested-only state.
    var ledLevel: Double = 1
    var enabled = true
    var help: String
    /// Called with true on press and false on release.
    let onPress: (Bool) -> Void

    @State private var pressed = false
    @Environment(\.panelPalette) private var palette

    var body: some View {
        let cap = self.cap == .record ? palette.recordCap : palette.keycap
        return VStack(spacing: 4) {
            // Clear acrylic skirt around a chunky cap with a grey LED window, as on the hardware.
            ZStack {
                RoundedRectangle(cornerRadius: 13)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.18)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.white.opacity(0.75), lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
                RoundedRectangle(cornerRadius: 11)
                    .fill(LinearGradient(colors: [cap, cap.opacity(0.82)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.7), Color.black.opacity(0.18)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1.2))
                    .padding(5)
                    .offset(y: pressed ? 2 : 0)
                    .shadow(color: .black.opacity(pressed ? 0.12 : 0.3), radius: pressed ? 1 : 3, y: pressed ? 1 : 3)
                Capsule()
                    .fill(lit ? palette.led(ledColor, level: ledLevel) : palette.ledOff ?? Color(white: 0.55))
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.6))
                    .shadow(color: lit ? palette.glow(ledColor, ledLevel) : .clear, radius: palette.ledGlow(6 * ledLevel))
                    .frame(width: LEDSize.keyWindow.width, height: LEDSize.keyWindow.height)
                    .offset(y: pressed ? -16 : -18)
            }
                .frame(width: 98, height: 88)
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

/// Small square function key (CLEAR, RANDOM, LFO ASSIGN, LFO SELECT). Reports a normal click, a
/// 1-second hold, and either with SHIFT (the effective SHIFT when the key went down). A hold fires
/// while the key is still down, as on the hardware; a ring fills when the hold means something.
struct FunctionKey: View {
    /// Width and height of the square cap; the panel aligns the OLED to the CLEAR/UP cap's edge.
    static let capSize: CGFloat = 54

    let title: String
    let subtitle: String
    var glow: Color = Theme.ledPink
    var enabled: Bool
    var help: String
    /// Effective SHIFT right now (virtual latch OR keyboard Shift).
    let shiftActive: Bool
    /// Whether a 1-second hold does something, given SHIFT at press time (draws the ring).
    var holdMatters: (Bool) -> Bool = { _ in false }
    /// Publishes the cap's centre under this ID so overlays can draw from the middle of the key.
    var anchorID: PanelAnchorID? = nil
    let onPress: (PressKind) -> Void

    @State private var down = false
    @State private var shiftAtPress = false
    @State private var holdFired = false
    @State private var progress: CGFloat = 0
    @State private var holdTask: Task<Void, Never>?
    @Environment(\.panelPalette) private var palette

    var body: some View {
        VStack(spacing: 6) {
            PanelLabel(primary: title, secondary: subtitle, highlightSecondary: shiftActive)
            // White cap in a clear / silver bezel, softly lit at its edge.
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [palette.metal(0.97).opacity(0.7), palette.metal(0.75).opacity(0.45)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(
                        LinearGradient(colors: [palette.metal(0.98), palette.metal(0.55)], startPoint: .top, endPoint: .bottom), lineWidth: 1.4))
                    .shadow(color: enabled ? palette.glow(glow, 0.35) : .clear, radius: palette.ledGlow(5))
                    .shadow(color: .black.opacity(0.28), radius: 3, y: 3)
                RoundedRectangle(cornerRadius: 5)
                    .fill(LinearGradient(colors: [palette.key(down ? 0.86 : 0.99), palette.key(0.88)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.black.opacity(0.12), lineWidth: 0.8))
                    .padding(6)
                    .offset(y: down ? 1.5 : 0)
                    .shadow(color: .black.opacity(down ? 0.08 : 0.2), radius: down ? 0.5 : 1.5, y: down ? 0.5 : 1.5)
            }
                .overlay(
                    RoundedRectangle(cornerRadius: 10).trim(from: 0, to: progress)
                        .stroke(shiftAtPress ? Theme.ledRed : glow, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .padding(-4)
                        .opacity(down && holdMatters(shiftAtPress) ? 1 : 0)
                )
                .frame(width: Self.capSize, height: Self.capSize)
                .anchorPreference(key: PanelAnchorKey.self, value: .center) { anchor in anchorID.map { [$0: anchor] } ?? [:] }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in begin() }
                    .onEnded { _ in end() })
        }
        .opacity(enabled ? 1 : 0.5)
        .help(help)
    }

    private func begin() {
        guard enabled, !down else { return }
        down = true
        shiftAtPress = shiftActive
        holdFired = false
        progress = 0
        withAnimation(.linear(duration: PressKind.holdSeconds)) { progress = 1 }
        holdTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(PressKind.holdSeconds * 1_000_000_000))
            guard !Task.isCancelled, down else { return }
            holdFired = true
            onPress(PressKind(shift: shiftAtPress, held: true))
        }
    }

    private func end() {
        guard down else { return }
        holdTask?.cancel()
        down = false
        progress = 0
        if !holdFired { onPress(PressKind(shift: shiftAtPress, held: false)) }
    }
}

/// Panel legend in the hardware style: bold italic name plus "/secondary*".
struct PanelLabel: View {
    let primary: String
    var secondary: String?
    var highlightSecondary = false
    @Environment(\.panelPalette) private var palette

    var body: some View {
        (Text(primary).font(.system(size: 18, weight: .heavy).width(.condensed).italic())
            .foregroundColor(highlightSecondary ? palette.ink.opacity(0.45) : palette.ink)
         // Fixed weight: a bolder SHIFT label is wider and would shift the centred legend sideways.
         + Text(secondary ?? "").font(.system(size: 14, weight: .medium).width(.condensed).italic())
            .foregroundColor(highlightSecondary ? palette.printed(Theme.ledRed) : palette.ink.opacity(0.8)))
            .lineLimit(1)
            .fixedSize()
    }
}
