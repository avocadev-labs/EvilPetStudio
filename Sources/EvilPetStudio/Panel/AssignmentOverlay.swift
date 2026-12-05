import EvilPetCore
import SwiftUI

/// Panel points the assignment overlay draws between.
enum PanelAnchorID: Hashable {
    case knob(Int)
    case assignHandle
}

/// Centres of the knobs and of the LFO ASSIGN cap, in panel coordinates.
struct PanelAnchorKey: PreferenceKey {
    static let defaultValue: [PanelAnchorID: Anchor<CGPoint>] = [:]
    static func reduce(value: inout [PanelAnchorID: Anchor<CGPoint>], nextValue: () -> [PanelAnchorID: Anchor<CGPoint>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// LFO ASSIGN on the panel, driven by explicit mouse events on the key (`MouseSequenceView` over
/// the cap; right-click falls through to the LFO menu). mouseDown starts one cable from the key
/// that follows the pointer; mouseUp on a knob assigns the selected software LFO there (left Shift
/// = the /…* parameter) and opens its depth editor; anywhere else (the key included) cancels.
/// ⌘ still held at release: no editor, and the key stays ready for the next drag while only the
/// cables made in that run are drawn; letting go of ⌘ ends it and hides them. The full view (every
/// knob any software LFO modulates, each with a depth chip: click to edit, right-click to remove)
/// is opened only from the right-click menu. Solid line = primary, dashed = secondary.
struct AssignmentOverlay<KeyMenu: View>: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.panelScale) private var scale
    let anchors: [PanelAnchorID: Anchor<CGPoint>]
    /// LFO ASSIGN's right-click menu (LFO 1 / 2 / 3, LFO Settings…); the mouse catcher covers the
    /// cap, so the menu has to live on the catcher.
    @ViewBuilder let keyMenu: () -> KeyMenu
    @State private var cable = AssignCable()
    @State private var holdTask: Task<Void, Never>?
    @State private var editing: UUID?

    private static var dropRadius: CGFloat { 48 }
    private static var chipSpacing: CGFloat { 36 }

    private typealias Knob = (slot: KnobSlot, point: CGPoint)

    /// One assignment drawn on the panel.
    private struct Route: Identifiable {
        let lfo: Int
        let assignment: ModAssignment
        let point: CGPoint
        let secondary: Bool
        /// Horizontal chip offset, so several LFOs on one parameter sit side by side.
        let chipOffset: CGFloat
        var id: UUID { assignment.id }
    }

    var body: some View {
        GeometryReader { proxy in
            let handle = anchors[.assignHandle].map { proxy[$0] }
            let knobs = PanelLayout.allKnobs.compactMap { slot in anchors[.knob(slot.id)].map { (slot: slot, point: proxy[$0]) } }
            let index = controller.selectedSoftwareLFO
            let color = Self.color(index)
            ZStack {
                if let handle {
                    if cable.isContinuous {
                        sessionCables(from: handle, knobs: knobs, color: color)
                        handleBall(at: handle, color: color)
                    }
                    if cable.isActive {
                        newCable(from: handle, knobs: knobs, index: index, color: color)
                    } else if !cable.isContinuous {
                        ForEach(routes(knobs: knobs)) { route in
                            line(from: handle, to: route.point, color: Self.color(route.lfo), secondary: route.secondary)
                            depthChip(route)
                        }
                        if controller.lfoAssignEditing { handleBall(at: handle, color: color) }
                    }
                    MouseSequenceView { mouse($0, handle: handle, knobs: knobs, index: index) }
                        .frame(width: FunctionKey.capSize, height: FunctionKey.capSize)
                        .contextMenu {
                            keyMenu()
                            Divider()
                            Button(controller.lfoAssignEditing ? "Hide Modulation Lines" : "Show Modulation Lines") {
                                controller.press(.lfoAssign, .click)
                            }
                            if controller.lfoAssignEditing {
                                Divider()
                                assignmentsMenu
                            }
                        }
                        .position(handle)
                        .help("Drag to a knob: assign software LFO \(index + 1); hold left Shift for the /…* parameter. Release anywhere else cancels.\n"
                            + "Keep ⌘ held to drag again for the next knob; let go of ⌘ to finish.\n"
                            + "Right-click: LFO 1 / 2 / 3, LFO Settings, show / hide every modulation line.")
                }
            }
        }
    }

    // MARK: - The one cable of a press

    private func mouse(_ event: MouseSequenceView.Event, handle: CGPoint, knobs: [Knob], index: Int) {
        switch event {
        case .down:
            editing = nil
            cable.mouseDown(shift: controller.shiftActive)
            startHoldTimer(handle: handle)
        case .dragged(let offset):
            cable.mouseDragged(to: panelOffset(offset))
        case .up(let offset, let command):
            holdTask?.cancel()
            let end = point(handle, panelOffset(offset))
            let outcome = cable.mouseUp(over: Self.region(at: end, knobs: knobs),
                                        shift: controller.shiftActive, command: command)
            apply(outcome, knobs: knobs, index: index)
        case .commandReleased:
            cable.commandReleased()
        }
    }

    private static func region(at point: CGPoint, knobs: [Knob]) -> AssignCable.Region {
        nearest(to: point, in: knobs).map { .knob(slotID: $0.slot.id) } ?? .elsewhere
    }

    /// SHIFT + 1 s hold on the key = EXPR, as before; the hold ends the press.
    private func startHoldTimer(handle: CGPoint) {
        holdTask?.cancel()
        holdTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(PressKind.holdSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            let onKey = Self.isOnKey(point(handle, cable.offset), handle: handle)
            apply(cable.holdElapsed(stillOnKey: onKey), knobs: [], index: controller.selectedSoftwareLFO)
        }
    }

    private func apply(_ outcome: AssignCable.Outcome, knobs: [Knob], index: Int) {
        switch outcome {
        case .none, .cancel:
            break
        case .openExpression:
            controller.press(.lfoAssign, .shiftHold)
        case .assign(let slotID, let secondary):
            guard let target = target(AssignCable.Pick(slotID: slotID, secondary: secondary), knobs: knobs) else { return }
            controller.assign(lfo: index, to: target)
            // A ⌘ run stays ready for the next drag, so no popover takes the focus; otherwise go
            // straight into depth: the new route's chip appears with its editor open.
            guard !cable.isContinuous else { return }
            editing = controller.softwareLFOs[index].assignments.first { $0.destination == target }?.id
        }
    }

    /// The parameter a picked knob modulates, or nil (with a status message) if it cannot be one.
    private func target(_ pick: AssignCable.Pick, knobs: [Knob]) -> ParameterID? {
        guard let slot = knobs.first(where: { $0.slot.id == pick.slotID })?.slot else { return nil }
        guard let target = StudioController.assignmentTarget(slot, shift: pick.secondary) else {
            controller.functionStatusMessage("\(slot.primaryLabel) cannot be a modulation destination.")
            return nil
        }
        return target
    }

    /// Window points → panel points (the panel may be drawn scaled).
    private func panelOffset(_ offset: CGSize) -> CGSize {
        CGSize(width: offset.width / scale, height: offset.height / scale)
    }

    private func point(_ origin: CGPoint, _ offset: CGSize) -> CGPoint {
        CGPoint(x: origin.x + offset.width, y: origin.y + offset.height)
    }

    private static func isOnKey(_ point: CGPoint, handle: CGPoint) -> Bool {
        abs(point.x - handle.x) <= FunctionKey.capSize / 2 && abs(point.y - handle.y) <= FunctionKey.capSize / 2
    }

    @ViewBuilder private func newCable(from handle: CGPoint, knobs: [Knob], index: Int, color: Color) -> some View {
        let end = point(handle, cable.offset)
        line(from: handle, to: end, color: color, secondary: controller.shiftActive)
        if let hit = Self.nearest(to: end, in: knobs) {
            Circle().stroke(color, lineWidth: 3).frame(width: 70, height: 70).position(hit.point)
                .allowsHitTesting(false)
            targetLabel(hit.slot, lfo: index, color: color).position(x: hit.point.x, y: hit.point.y - 48)
        }
    }

    /// The cables of the current ⌘ run, shown until ⌘ is released.
    @ViewBuilder private func sessionCables(from handle: CGPoint, knobs: [Knob], color: Color) -> some View {
        ForEach(cable.sessionPicks, id: \.slotID) { pick in
            if let picked = knobs.first(where: { $0.slot.id == pick.slotID }) {
                line(from: handle, to: picked.point, color: color, secondary: pick.secondary)
            }
        }
    }

    // MARK: - Existing assignments

    private static func color(_ lfo: Int) -> Color {
        Theme.lfoColor(LFOSelection(rawValue: lfo + 1) ?? .lfo1)
    }

    /// Every LFO's routes while the lines are shown; otherwise only the one whose depth is being edited.
    private func routes(knobs: [Knob]) -> [Route] {
        let all = controller.softwareLFOs.indices.flatMap { lfo in
            controller.softwareLFOs[lfo].assignments.map { (lfo: lfo, assignment: $0) }
        }
        let visible = controller.lfoAssignEditing ? all : all.filter { $0.assignment.id == editing }
        return visible.compactMap { item in
            guard let target = Self.knob(for: item.assignment.destination, in: knobs) else { return nil }
            let sharing = visible.filter { $0.assignment.destination == item.assignment.destination }
            let position = sharing.firstIndex { $0.assignment.id == item.assignment.id } ?? 0
            let offset = (CGFloat(position) - CGFloat(sharing.count - 1) / 2) * Self.chipSpacing
            return Route(lfo: item.lfo, assignment: item.assignment, point: target.point, secondary: target.secondary, chipOffset: offset)
        }
    }

    /// The ball over the LFO ASSIGN cap while the lines are shown or a ⌘ run is ready. Purely visual: the mouse catcher
    /// above it takes clicks, and its right-click menu lists every assignment.
    private func handleBall(at handle: CGPoint, color: Color) -> some View {
        Circle().fill(color).overlay(Circle().stroke(.white, lineWidth: 2))
            .frame(width: 18, height: 18)
            .shadow(color: color, radius: 6)
            .position(handle)
            .allowsHitTesting(false)
    }

    /// "LFO 1 → SPREAD" above the knob under the pointer; follows left Shift live.
    private func targetLabel(_ slot: KnobSlot, lfo: Int, color: Color) -> some View {
        let target = StudioController.assignmentTarget(slot, shift: controller.shiftActive)
        let name = target.map { ParameterRegistry.definition($0).name } ?? "not assignable"
        return Text("LFO \(lfo + 1) → \(name)")
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Capsule().fill(Color.black.opacity(0.85)))
            .overlay(Capsule().stroke(color, lineWidth: 1.5))
            .foregroundStyle(.white)
            .fixedSize()
            .allowsHitTesting(false)
    }

    /// Right-click on LFO ASSIGN while the lines are shown: every software LFO's assignments (not only the selected one's),
    /// each with its depth and a Remove item.
    @ViewBuilder private var assignmentsMenu: some View {
        ForEach(controller.softwareLFOs.indices, id: \.self) { index in
            let lfo = controller.softwareLFOs[index]
            let selected = index == controller.selectedSoftwareLFO
            Section("LFO \(index + 1)\(selected ? " (selected)" : "")\(lfo.enabled ? "" : " — off")") {
                if lfo.assignments.isEmpty {
                    Text("No assignments")
                }
                ForEach(PanelLayout.sortedByKnob(lfo.assignments, by: \.destination)) { assignment in
                    let name = ParameterRegistry.definition(assignment.destination).name
                    Menu("\(name)  \(assignment.depthLabel)") {
                        Button("Remove \(name)") { controller.removeAssignment(lfo: index, assignment: assignment.id) }
                    }
                }
            }
        }
    }

    private func line(from start: CGPoint, to end: CGPoint, color: Color, secondary: Bool) -> some View {
        Path { path in
            path.move(to: start)
            path.addLine(to: end)
        }
        .stroke(color.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: secondary ? [6, 4] : []))
        .allowsHitTesting(false)
    }

    private func depthChip(_ route: Route) -> some View {
        let assignment = route.assignment
        let name = ParameterRegistry.definition(assignment.destination).name
        let color = Self.color(route.lfo)
        return Button {
            editing = assignment.id
        } label: {
            Text("\(route.secondary ? "/" : "")\(assignment.depthLabel)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.8)))
                .overlay(Capsule().stroke(color, lineWidth: 1.5))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help("LFO \(route.lfo + 1) → \(name): \(Int(assignment.depthPercent))%. Click to set depth, right-click to remove.")
        .contextMenu { Button("Remove \(name)") { controller.removeAssignment(lfo: route.lfo, assignment: assignment.id) } }
        .popover(isPresented: Binding(get: { editing == assignment.id }, set: { if !$0 { editing = nil } })) {
            DepthEditor(index: route.lfo, assignmentID: assignment.id, name: name).environmentObject(controller)
        }
        .position(x: route.point.x + route.chipOffset, y: route.point.y + (route.secondary ? 46 : 30))
    }

    private static func nearest(to point: CGPoint, in knobs: [Knob]) -> Knob? {
        knobs.map { ($0, hypot($0.point.x - point.x, $0.point.y - point.y)) }
            .filter { $0.1 <= dropRadius }
            .min { $0.1 < $1.1 }?.0
    }

    private static func knob(for destination: ParameterID, in knobs: [Knob]) -> (point: CGPoint, secondary: Bool)? {
        for knob in knobs {
            if knob.slot.parameter(shift: false, lfo: .lfo1) == destination { return (knob.point, false) }
            if knob.slot.parameter(shift: true, lfo: .lfo1) == destination { return (knob.point, true) }
        }
        return nil
    }
}

private struct PanelScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }

extension EnvironmentValues {
    /// Scale the panel is drawn at, so window-point mouse offsets can be mapped to panel points.
    var panelScale: CGFloat {
        get { self[PanelScaleKey.self] }
        set { self[PanelScaleKey.self] = newValue }
    }
}

/// Bipolar depth editor for one assignment (−100…+100 %).
private struct DepthEditor: View {
    @EnvironmentObject private var controller: StudioController
    let index: Int
    let assignmentID: UUID
    let name: String

    var body: some View {
        let depth = controller.softwareLFOs[index].assignments.first { $0.id == assignmentID }?.depthPercent ?? 0
        VStack(alignment: .leading, spacing: 8) {
            Text("LFO \(index + 1) → \(name)").font(.headline)
            HStack {
                Text("−100")
                Slider(value: Binding(get: { depth }, set: { controller.setDepth(lfo: index, assignment: assignmentID, depthPercent: $0.rounded()) }),
                       in: -100...100)
                Text("+100")
            }
            .font(.caption)
            HStack {
                Text("Depth \(depth >= 0 ? "+" : "")\(Int(depth)) %").monospacedDigit()
                Spacer()
                Button("0") { controller.setDepth(lfo: index, assignment: assignmentID, depthPercent: 0) }
                Button("Remove", role: .destructive) { controller.removeAssignment(lfo: index, assignment: assignmentID) }
            }
            Text("Software modulation, sent as MIDI CC. Not the PET's own LFO assignment.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 300)
    }
}

/// EXPR (SHIFT + LFO ASSIGN, 1 s). CC1 is the expression pedal over MIDI (manual p. 27, 29).
struct ExpressionPanelView: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        let value = controller.value(.expression)
        VStack(alignment: .leading, spacing: 10) {
            Text("EXPR — Expression (CC1)").font(.headline)
            Text("CC1 acts exactly like the expression pedal: it morphs the knobs between the preset's SET DOWN (0) and SET UP (127) states. The PET sends CC1 when its pedal moves.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Down")
                Slider(value: Binding(get: { Double(value) }, set: { controller.setValue(.expression, UInt8($0.rounded())) }), in: 0...127)
                Text("Up")
            }
            HStack {
                Text("CC1 = \(value)").monospacedDigit()
                Text(Theme.originHelp(controller.origin(.expression))).foregroundStyle(.secondary)
                Spacer()
                Button("Down 0") { controller.setValue(.expression, 0) }
                Button("Up 127") { controller.setValue(.expression, 127) }
            }
            .font(.caption)
            Divider()
            Text("Setting up the morph (which knobs move, SET DOWN / SET UP / APPLY) is only possible on the PET: hold SHIFT + LFO ASSIGN for 1 second there. That menu has no MIDI command, so the editor cannot read or change the stored morph.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 380)
    }
}
