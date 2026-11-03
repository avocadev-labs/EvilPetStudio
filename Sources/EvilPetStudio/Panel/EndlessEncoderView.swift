import EvilPetCore
import SwiftUI

/// The big endless push-encoder. A relative control: drag or scroll steps the preset index
/// (clamped, no wrap); a click presses it. The hardware encoder has no marker, so the knob is a
/// clean, stationary brushed-aluminium dial — no indicator, arc or visible angular rotation — with
/// a brief pressed-in animation on click.
///
/// Encoder push has no dedicated MIDI command on the EVIL PET; its only documented remote effect is
/// loading the selected preset (Program Change, fw v1.56+), so push is wired to that. No MIDI is
/// invented for the push. Rotation and push are handled separately, and a rotate never pushes.
struct EndlessEncoderView: View {
    @EnvironmentObject private var controller: StudioController
    var diameter: CGFloat = 72

    @State private var dragActive = false
    @State private var dragLastSteps = 0
    @State private var dragMoved = false
    @State private var pressed = false
    @State private var hovering = false
    @Environment(\.panelPalette) private var palette

    /// Points of vertical drag per step.
    private let pointsPerStep: Double = 9
    /// Movement past this many points counts as a rotation, not a push.
    private let moveThreshold: CGFloat = 3

    /// One relative step of rotation: navigate the Settings menu when open, else step the preset.
    private func rotate(_ delta: Int) {
        guard delta != 0 else { return }
        if controller.settingsMenuOpen { controller.navigateSettings(delta) }
        else { controller.turnEncoder(by: delta) }
    }

    /// A push: open Settings, or (already open) enter the highlighted row.
    private func push() {
        if controller.settingsMenuOpen { controller.activateSetting() }
        else { controller.openSettings() }
    }

    var body: some View {
        knob
            .scaleEffect(pressed ? 0.95 : 1)
            .brightness(pressed ? -0.06 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: pressed)
            .frame(width: diameter + 10, height: diameter + 10)
            .contentShape(Circle())
            .gesture(pressAndRotate)
            .onHover { hovering = $0 }
            .scrollAdjustable(value: UInt8(controller.programIndex)) { newValue in
                rotate(Int(newValue) - controller.programIndex)
            }
            .help("Click to open Settings; rotate to move through it; click again to change the row. "
                  + "When Settings is closed, rotate to pick a preset and use LOAD to send it. "
                  + "Encoder push has no dedicated MIDI command.")
            .accessibilityLabel("Preset encoder")
            .accessibilityValue("PC \(controller.programIndex + 1)")
    }

    private var knob: some View {
        ZStack {
            // Ridged metal bezel around the edge.
            Circle()
                .fill(RadialGradient(colors: [palette.grip(0.30), palette.grip(0.12)],
                                     center: .center, startRadius: diameter * 0.30, endRadius: diameter * 0.52))
                .overlay(Knurl(count: 72).stroke(Color.white.opacity(0.10), lineWidth: 0.8))
                .overlay(Circle().strokeBorder(Color.black.opacity(0.5), lineWidth: 1))
                .frame(width: diameter, height: diameter)
                .shadow(color: .black.opacity(pressed ? 0.3 : 0.45), radius: pressed ? 2 : 4, x: 0, y: pressed ? 1 : 3)

            // Brushed aluminium cap: circular grain plus a soft directional highlight.
            Circle()
                .fill(AngularGradient(gradient: Gradient(colors: [
                    palette.metal(0.92), palette.metal(0.66), palette.metal(0.84),
                    palette.metal(0.60), palette.metal(0.90), palette.metal(0.66), palette.metal(0.92),
                ]), center: .center))
                .overlay(
                    Circle().fill(RadialGradient(
                        colors: [Color.white.opacity(0.55), Color.clear],
                        center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: diameter * 0.5))
                )
                .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.7))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5).padding(0.7))
                .frame(width: diameter * 0.72, height: diameter * 0.72)
                .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 1)
        }
        .overlay {
            Circle().stroke(palette.ink.opacity(hovering ? 0.30 : 0), lineWidth: 2)
                .frame(width: diameter + 10, height: diameter + 10)
                .animation(.easeOut(duration: 0.12), value: hovering)
                .allowsHitTesting(false)
        }
    }

    /// One gesture distinguishes a push (press with no travel) from a rotation (drag). minimumDistance
    /// 0 so the press-in animation starts immediately; the push only fires if the pointer never moved.
    private var pressAndRotate: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                if !dragActive {
                    dragActive = true
                    dragLastSteps = 0
                    dragMoved = false
                    pressed = true
                }
                if abs(gesture.translation.height) > moveThreshold || abs(gesture.translation.width) > moveThreshold {
                    dragMoved = true
                    pressed = false  // it's a turn, not a push
                }
                if dragMoved {
                    let steps = Int((-gesture.translation.height / pointsPerStep).rounded())
                    rotate(steps - dragLastSteps)  // apply only the incremental change
                    dragLastSteps = steps
                }
            }
            .onEnded { _ in
                if !dragMoved {
                    pressed = false
                    push()
                }
                dragActive = false
                dragMoved = false
            }
    }
}
