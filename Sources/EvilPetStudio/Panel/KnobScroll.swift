import AppKit
import EvilPetCore
import SwiftUI

/// Routes scroll-wheel / trackpad events to whichever adjustable control the pointer is over.
/// One shared instance drives every knob and the encoder, so there is no per-knob event plumbing.
/// A single `.scrollWheel` monitor (installed by `WindowActivationMonitor`) calls `handle`.
@MainActor
final class KnobScrollHub {
    static let shared = KnobScrollHub()

    private var activeID: UUID?
    private var handler: ((Int) -> Void)?
    private var accumulated: Double = 0

    /// Points of precise (trackpad) scroll that equal one MIDI step.
    private let pointsPerStep: Double = 6

    /// The hovered control registers the closure that applies a signed MIDI-step delta.
    func enter(_ id: UUID, _ apply: @escaping (Int) -> Void) {
        activeID = id
        handler = apply
        accumulated = 0
    }

    /// The control clears itself on hover-out; ignored if another control already took over.
    func leave(_ id: UUID) {
        guard activeID == id else { return }
        activeID = nil
        handler = nil
        accumulated = 0
    }

    /// Applies a scroll to the hovered control. Takes scalars (NSEvent is not Sendable). Returns
    /// true when consumed, so the caller can swallow the event and stop the panel from scrolling.
    func handle(deltaY: Double, precise: Bool, optionDown: Bool) -> Bool {
        guard let handler else { return false }
        // ⌥ = coarse (5 per step). ⇧ = fine; integer CCs have no sub-unit, so fine stays 1 per step.
        let unit = optionDown ? 5 : 1
        if precise {
            accumulated += deltaY
            while abs(accumulated) >= pointsPerStep {
                let direction = accumulated > 0 ? 1 : -1
                handler(direction * unit)
                accumulated -= Double(direction) * pointsPerStep
            }
        } else if deltaY != 0 {
            handler((deltaY > 0 ? 1 : -1) * unit)
        }
        return true
    }
}

/// Makes any control scroll-adjustable: scrolling while hovered changes `value` through `onChange`,
/// clamped to 0…127. Scroll up increases. Reused by `KnobView` and the advanced-editor sliders.
struct ScrollAdjustable: ViewModifier {
    let value: UInt8
    let onChange: (UInt8) -> Void

    @State private var id = UUID()
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                hovering = inside
                register(inside)
            }
            .onChange(of: value) { _, _ in
                if hovering { register(true) }  // re-capture the fresh value for relative steps
            }
            .onDisappear { KnobScrollHub.shared.leave(id) }
    }

    private func register(_ active: Bool) {
        if active {
            let current = value
            KnobScrollHub.shared.enter(id) { steps in
                onChange(ValueCodec.clamp(Int(current) + steps))
            }
        } else {
            KnobScrollHub.shared.leave(id)
        }
    }
}

extension View {
    /// Scroll over this control to change `value` (0…127), ⌥ for coarse steps.
    func scrollAdjustable(value: UInt8, onChange: @escaping (UInt8) -> Void) -> some View {
        modifier(ScrollAdjustable(value: value, onChange: onChange))
    }
}
