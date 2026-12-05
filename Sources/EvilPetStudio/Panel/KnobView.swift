import EvilPetCore
import SwiftUI

/// Metallic knob with a knurled skirt. Drag vertically to change (⌥ for fine steps),
/// double-click to reset. Reports 0…127 values.
struct KnobView: View {
    let value: UInt8
    var diameter: CGFloat = 74
    var accent: Color = Theme.ledBlue
    let onChange: (UInt8) -> Void
    let onReset: () -> Void

    @State private var dragStart: UInt8?
    @State private var hovering = false
    @Environment(\.panelPalette) private var palette

    private var angle: Angle { .degrees(-135 + 270 * ValueCodec.normalized(value)) }

    var body: some View {
        ZStack {
            // Printed scale: seven ticks from 7 to 5 o'clock, as on the panel.
            ForEach(0..<7, id: \.self) { index in
                Capsule()
                    .fill(palette.ink.opacity(0.85))
                    .frame(width: 1.6, height: 6)
                    .offset(y: -(diameter / 2 + 7))
                    .rotationEffect(.degrees(-135 + Double(index) * 45))
            }
            // Contact shadow on the enclosure.
            Ellipse()
                .fill(Color.black.opacity(0.28))
                .frame(width: diameter * 0.98, height: diameter * 0.9)
                .offset(x: 1.5, y: 4)
                .blur(radius: 3)
            // Dark knurled skirt with fine ridges.
            Circle()
                .fill(RadialGradient(colors: [palette.grip(0.2), palette.grip(0.05)], center: .center,
                                     startRadius: diameter * 0.28, endRadius: diameter * 0.52))
                .overlay(Knurl(count: 56).stroke(palette.grip(0.42).opacity(0.55), lineWidth: 0.9))
                .overlay(Circle().strokeBorder(Color.black.opacity(0.7), lineWidth: 1))
                .frame(width: diameter, height: diameter)
            // Brushed aluminium cap with a soft top-left highlight and a bevelled rim.
            Circle()
                .fill(AngularGradient(colors: [palette.metal(0.97), palette.metal(0.66), palette.metal(0.9), palette.metal(0.6),
                                               palette.metal(0.94), palette.metal(0.68), palette.metal(0.97)], center: .center))
                .overlay(Circle().fill(RadialGradient(colors: [Color.white.opacity(0.6), .clear],
                                                      center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: diameter * 0.4)))
                .overlay(Circle().strokeBorder(LinearGradient(colors: [Color.white.opacity(0.9), palette.metal(0.35)],
                                                              startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
                .frame(width: diameter * 0.64, height: diameter * 0.64)
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
            // Pointer line engraved on the cap.
            Capsule()
                .fill(palette.ink)
                .frame(width: 2.6, height: diameter * 0.3)
                .offset(y: -diameter * 0.16)
                .rotationEffect(angle)
        }
        .frame(width: diameter + 22, height: diameter + 22)
        .overlay {
            // Subtle hover highlight so it is clear which parameter the scroll will adjust.
            Circle()
                .stroke(accent.opacity(hovering ? 0.7 : 0), lineWidth: 2)
                .frame(width: diameter + 4, height: diameter + 4)
                .shadow(color: accent.opacity(hovering ? 0.5 : 0), radius: 5)
                .animation(.easeOut(duration: 0.12), value: hovering)
                .allowsHitTesting(false)
        }
        .contentShape(Circle())
        .gesture(drag)
        .onTapGesture(count: 2, perform: onReset)
        .onHover { hovering = $0 }
        .scrollAdjustable(value: value, onChange: onChange)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            onChange(ValueCodec.clamp(Int(value) + (direction == .increment ? 1 : -1)))
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { gesture in
                let start = dragStart ?? value
                if dragStart == nil { dragStart = start }
                let fine = NSEvent.modifierFlags.contains(.option)
                let delta = -gesture.translation.height / (fine ? 6 : 1.5)
                onChange(ValueCodec.clamp(Int(start) + Int(delta.rounded())))
            }
            .onEnded { _ in dragStart = nil }
    }
}

/// Radial grip lines of the knob skirt.
struct Knurl: Shape {
    let count: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = rect.width / 2
        let inner = outer * 0.74
        for index in 0..<count {
            let theta = Double(index) / Double(count) * 2 * .pi
            path.move(to: CGPoint(x: center.x + inner * cos(theta), y: center.y + inner * sin(theta)))
            path.addLine(to: CGPoint(x: center.x + outer * cos(theta), y: center.y + outer * sin(theta)))
        }
        return path
    }
}

/// LED sizes on the panel (40 % larger than the first design, so they read in the popover too).
enum LEDSize {
    static let knob: CGFloat = 14
    static let lfoSelect: CGFloat = 13
    static let card: CGFloat = 7
    static let keyWindow = CGSize(width: 34, height: 10)
}

/// Panel LED whose brightness follows a value, like the knob LEDs on the hardware: a dark lens when
/// off; lit, the colour with a hot centre and a soft glow. Powered off (disconnected), flat grey.
struct LEDView: View {
    let color: Color
    let level: Double
    var size: CGFloat = LEDSize.knob
    /// Keeps a thin ring of the LED's colour while it is dark, so a row of LEDs (LFO 1 / 2 / 3)
    /// still shows which is which.
    var tintedRim = false
    @Environment(\.panelPalette) private var palette

    /// Below this a LED reads as off: no glow, so dark LEDs stay dark.
    private static let glowThreshold = 0.15

    var body: some View {
        ZStack {
            if let off = palette.ledOff {
                Circle().fill(off)
            } else {
                Circle().fill(Color(white: 0.14))
                LEDLens(color: color, size: size).opacity(level)
                if tintedRim {
                    Circle().strokeBorder(color.opacity(0.7 * (1 - level)), lineWidth: 1.4)
                }
            }
        }
        .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 0.6))
        .frame(width: size, height: size)
        .shadow(color: level > Self.glowThreshold ? palette.glow(color, 0.75 * level) : .clear,
                radius: palette.ledGlow(size * (0.25 + 0.3 * level)))
    }
}

/// A lit LED's face: full colour with a bright, slightly off-centre hot spot.
private struct LEDLens: View {
    let color: Color
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(color)
            .overlay(Circle().fill(RadialGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0)],
                                                  center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: size * 0.42)))
    }
}

/// A knob's modulation LED for the selected software LFO, driven only by its saved non-zero
/// assignments (never by SHIFT being held): blue glass = primary parameter, pink-red glass = SHIFT
/// (/…*) parameter, a glass marble holding both lights = both, a dark unlit lens = none.
struct ModulationLEDView: View {
    let indicator: ModulationIndicator
    var size: CGFloat = LEDSize.knob

    var body: some View {
        switch indicator {
        case .none: LEDView(color: Theme.ledBlue, level: 0, size: size)
        case .primary: GlassLED(style: .blue, size: size)
        case .secondary: GlassLED(style: .red, size: size)
        case .both: GlassLED(style: .dual, size: size)
        }
    }
}

/// A lit modulation LED as a small glass marble: a coloured body darkening toward the edge, the
/// light(s) inside, a curved specular highlight, a glass rim and a soft glow. Layered radial
/// gradients after the user's reference SVG (120 × 120 view box, LED radius 40), every length
/// scaled to `size`. `.dual` puts blue light on the left and pink-red on the right, meeting in violet.
private struct GlassLED: View {
    enum Style { case blue, red, dual }

    let style: Style
    let size: CGFloat
    @Environment(\.panelPalette) private var palette

    private static let blue = Color(hex: 0x438BFF)
    private static let red = Color(hex: 0xFF426B)

    var body: some View {
        if let off = palette.ledOff {
            Circle().fill(off)
                .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 0.6))
                .frame(width: size, height: size)
        } else {
            marble
                .frame(width: size, height: size)
                // Soft halo in the body colour (reference: r 48 at 18 %).
                .background(Circle().fill(halo.opacity(0.18)).frame(width: size * 1.2, height: size * 1.2))
                .modifier(Glow(style: style, size: size, palette: palette))
        }
    }

    private var marble: some View {
        ZStack {
            Circle().fill(RadialGradient(stops: bodyColors.enumerated().map { .init(color: $1, location: [0, 0.7, 1][$0]) },
                                         center: .center, startRadius: 0, endRadius: size / 2))
            switch style {
            case .blue: Circle().fill(light(Self.blue, at: UnitPoint(x: 0.45, y: 0.55)))
            case .red: Circle().fill(light(Self.red, at: UnitPoint(x: 0.45, y: 0.55)))
            case .dual:
                // Off-centre so each side keeps its colour and they mix only in the middle.
                Circle().fill(light(Self.blue, at: UnitPoint(x: 0.2375, y: 0.55)))
                Circle().fill(light(Self.red, at: UnitPoint(x: 0.7875, y: 0.5125)))
            }
            Ellipse()
                .fill(EllipticalGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0)]))
                .frame(width: size * 0.65, height: size * 0.375)
                .position(x: size * 0.35, y: size * 0.2)
                .opacity(0.8)
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(Color(hex: 0x67606F), lineWidth: max(size * 0.0375, 0.6)))
        .overlay(Circle().stroke(Color.white.opacity(0.23), lineWidth: max(size * 0.019, 0.4)))
    }

    /// Body colours at the centre, 70 % and the edge.
    private var bodyColors: [Color] {
        switch style {
        case .blue: return [Color(hex: 0x4A86F0), Color(hex: 0x2C55B8), Color(hex: 0x1C2238)]
        case .red: return [Color(hex: 0xF0507A), Color(hex: 0xB52C4F), Color(hex: 0x2E1D28)]
        case .dual: return [Color(hex: 0xA949DB), Color(hex: 0x713DAA), Color(hex: 0x272539)]
        }
    }

    private var halo: Color {
        switch style {
        case .blue: return Self.blue
        case .red: return Self.red
        case .dual: return Color(hex: 0xA34DDE)
        }
    }

    /// One light, full at its centre and gone at 0.66 × the LED diameter (a touch stronger and wider
    /// than the reference's 95 % / 0.61 so the colours still read at 14 pt).
    private func light(_ color: Color, at center: UnitPoint) -> RadialGradient {
        RadialGradient(colors: [color, color.opacity(0)], center: center, startRadius: 0, endRadius: size * 0.66)
    }

    /// Outer glow: one colour for a single light; blue to the left and red to the right for `.dual`.
    private struct Glow: ViewModifier {
        let style: Style
        let size: CGFloat
        let palette: PanelPalette

        func body(content: Content) -> some View {
            switch style {
            case .blue: content.shadow(color: palette.glow(GlassLED.blue, 0.7), radius: palette.ledGlow(size * 0.35))
            case .red: content.shadow(color: palette.glow(GlassLED.red, 0.7), radius: palette.ledGlow(size * 0.35))
            case .dual:
                content
                    .shadow(color: palette.glow(GlassLED.blue, 0.55), radius: palette.ledGlow(size * 0.3), x: -size * 0.12)
                    .shadow(color: palette.glow(GlassLED.red, 0.55), radius: palette.ledGlow(size * 0.3), x: size * 0.12)
            }
        }
    }
}
