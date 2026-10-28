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

    /// The live value and setter, refreshed on every render. The hub calls through this box, so a
    /// knob whose parameter changes under the pointer (SHIFT toggled, LFO cycled) is always
    /// adjusted on its current layer, even when both layers hold the same value.
    @MainActor final class Target {
        var value: UInt8 = 0
        var onChange: (UInt8) -> Void = { _ in }

        func step(_ steps: Int) {
            value = ValueCodec.clamp(Int(value) + steps)
            onChange(value)
        }
    }

    @State private var id = UUID()
    @State private var target = Target()

    func body(content: Content) -> some View {
        target.value = value
        target.onChange = onChange
        return content
            .onHover { inside in
                if inside {
                    KnobScrollHub.shared.enter(id) { [target] steps in target.step(steps) }
                } else {
                    KnobScrollHub.shared.leave(id)
                }
            }
            .onDisappear { KnobScrollHub.shared.leave(id) }
    }
}

extension View {
    /// Scroll over this control to change `value` (0…127), ⌥ for coarse steps.
    func scrollAdjustable(value: UInt8, onChange: @escaping (UInt8) -> Void) -> some View {
        modifier(ScrollAdjustable(value: value, onChange: onChange))
    }
}
