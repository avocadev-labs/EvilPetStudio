import EvilPetCore
import SwiftUI

/// Metallic knob with a knurled skirt. Drag vertically to change (⌥ for fine steps),
/// double-click to reset. Reports 0…127 values.
struct KnobView: View {
    let value: UInt8
    var diameter: CGFloat = 54
    var accent: Color = Theme.ledBlue
    let onChange: (UInt8) -> Void
    let onReset: () -> Void

    @State private var dragStart: UInt8?
    @State private var hovering = false

    private var angle: Angle { .degrees(-135 + 270 * ValueCodec.normalized(value)) }

    var body: some View {
        ZStack {
            // Value arc around the knob.
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(Theme.ink.opacity(0.18), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .frame(width: diameter + 10, height: diameter + 10)
            Circle()
                .trim(from: 0, to: 0.75 * ValueCodec.normalized(value))
                .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .frame(width: diameter + 10, height: diameter + 10)
            // Knurled black skirt.
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.22), Color(white: 0.05)], center: .center,
                                     startRadius: diameter * 0.2, endRadius: diameter * 0.55))
                .overlay(Knurl(count: 36).stroke(Color(white: 0.32), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 3, x: 1, y: 3)
                .frame(width: diameter, height: diameter)
            // Brushed metal cap.
            Circle()
                .fill(AngularGradient(colors: [Color(white: 0.96), Color(white: 0.62), Color(white: 0.92),
                                               Color(white: 0.58), Color(white: 0.96)], center: .center))
                .overlay(Circle().stroke(Color(white: 0.45), lineWidth: 0.7))
                .frame(width: diameter * 0.66, height: diameter * 0.66)
            Capsule()
                .fill(Theme.ink)
                .frame(width: 3, height: diameter * 0.3)
                .offset(y: -diameter * 0.17)
                .rotationEffect(angle)
        }
        .frame(width: diameter + 12, height: diameter + 12)
        .overlay {
            // Subtle hover highlight so it is clear which parameter the scroll will adjust.
            Circle()
                .stroke(accent.opacity(hovering ? 0.7 : 0), lineWidth: 2)
                .frame(width: diameter + 12, height: diameter + 12)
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

/// Panel LED whose brightness follows a value, like the knob LEDs on the hardware.
struct LEDView: View {
    let color: Color
    let level: Double
    var size: CGFloat = 11

    var body: some View {
        Circle()
            .fill(color.opacity(0.25 + 0.75 * level))
            .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 0.5))
            .shadow(color: color.opacity(level), radius: 2 + 5 * level)
            .frame(width: size, height: size)
    }
}
