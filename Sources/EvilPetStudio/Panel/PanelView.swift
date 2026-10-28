import EvilPetCore
import SwiftUI

/// The EVIL PET front panel. Knobs edit the primary layer, or the SHIFT layer while SHIFT is
/// latched/held; each knob also shows its other layer's value so both stay visible.
struct PanelView: View {
    @EnvironmentObject private var controller: StudioController
    @State private var confirmInit = false
    @State private var showModMatrix = false
    @State private var showLocks = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            knobRow(PanelLayout.topRow)
            Rectangle().fill(Theme.ink.opacity(0.6)).frame(height: 1).padding(.vertical, 4)
            knobRow(PanelLayout.bottomRow)
            Rectangle().fill(Theme.ink.opacity(0.6)).frame(height: 1).padding(.vertical, 4)
            controlsArea
        }
        .padding(22)
        .frame(width: 900)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Theme.enclosure, Theme.enclosureEdge], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
        )
    }

    private func knobRow(_ slots: [KnobSlot]) -> some View {
        HStack(spacing: 0) {
            ForEach(slots) { slot in
                KnobCell(slot: slot)
                    .frame(maxWidth: .infinity)
                if PanelLayout.dividerAfter.contains(slot.id) {
                    Rectangle().fill(Theme.ink.opacity(0.6)).frame(width: 1, height: 120)
                }
            }
        }
    }

    private var recordHelp: String {
        switch controller.recordState {
        case .unknown: return "CC69 Record Enable. State unknown until the hardware reports or you toggle it."
        case .on: return "CC69 Record Enable — ON. Click to turn off."
        case .off: return "CC69 Record Enable — OFF. Click to turn on."
        }
    }

    private var controlsArea: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 16) {
                Keycap(title: "RECORD", subtitle: controller.recordState == .unknown ? " ?" : nil,
                       cap: Theme.recordCap, ledColor: Theme.ledRed, lit: controller.recordState == .on,
                       help: recordHelp) { pressed in
                    if pressed { controller.toggleRecord() }
                }
                Keycap(title: "BYPASS", subtitle: " CC59", lit: controller.bypassActive,
                       enabled: controller.bypassAvailable,
                       help: "Toggles CC59 Bypass. In the fw 1.63 CC map; not in the manual. Polarity >63 = on.") { pressed in
                    if pressed { controller.toggleBypass() }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                functionKeys
                HStack(alignment: .center, spacing: 26) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("EVIL PET").font(.system(size: 26, weight: .black)).foregroundStyle(Theme.ink)
                        OLEDView()
                        Text("G R A N U L A R   P R O C E S S O R").font(.system(size: 8, weight: .medium))
                            .foregroundStyle(Theme.ink.opacity(0.7))
                    }
                    EncoderView()
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 16) {
                Keycap(title: "SHIFT", subtitle: "/*", ledColor: Theme.ledRed, lit: controller.shiftActive,
                       help: "The single source of truth for the secondary /…* layer. Click to toggle; the keyboard Shift key no longer controls it.") { pressed in
                    if pressed { controller.shiftLatched.toggle() }
                }
                Keycap(title: "PLAY", subtitle: " CC58", lit: controller.playHeld,
                       help: "Toggles PLAY via CC58 (fw-verified). Note 60 does not drive the transport on the hardware. Latch: \(controller.playLatch ? "on" : "off") — set in Setup.") { pressed in
                    controller.play(pressed: pressed)
                }
            }
        }
        .padding(.top, 10)
    }

    private var functionKeys: some View {
        HStack(spacing: 30) {
            FunctionKey(title: "CLEAR/UP", subtitle: "/init*", enabled: true,
                        help: "INIT: resets the sound parameters to neutral defaults over MIDI (with undo). "
                            + "Clearing the recorded buffer is hardware-only — no MIDI command exists.") {
                confirmInit = true
            }
            FunctionKey(title: "RANDOM", subtitle: "/r.mod*", enabled: true,
                        help: "App-side randomizer: sends random values to the unlocked sound CCs (MIX excluded). "
                            + "Not the device's internal RANDOM. Right-click for locks and undo.") {
                controller.randomizeParameters()
            }
            .contextMenu {
                Button("Undo last RANDOM / INIT") { controller.undoFunction() }.disabled(!controller.canUndoFunction)
                Button("Configure parameter locks…") { showLocks = true }
            }
            FunctionKey(title: "LFO ASSIGN", subtitle: "/expr*", glow: Theme.ledPink,
                        enabled: true,
                        help: "The device's LFO ASSIGN has no MIDI command, so it cannot be set remotely. "
                            + "This opens an editor-only software modulation route instead.") {
                showModMatrix = true
            }
            VStack(spacing: 4) {
                FunctionKey(title: "LFO SELECT", subtitle: "/clear*", glow: Theme.lfoColor(controller.lfoSelection), enabled: true,
                            help: "Chooses which LFO the LFO SPEED/type knob addresses in the app (CC76–78 / 81–83), "
                                + "with independent values per LFO. The device's own LFO selection cannot be changed over MIDI.") {
                    controller.cycleLFO()
                }
                HStack(spacing: 6) {
                    ForEach(LFOSelection.allCases, id: \.self) { lfo in
                        LEDView(color: Theme.lfoColor(lfo), level: controller.lfoSelection == lfo ? 1 : 0.05, size: 8)
                    }
                }
            }
            if controller.canUndoFunction {
                Button("Undo") { controller.undoFunction() }
                    .controlSize(.small)
                    .help("Restore the parameters from before the last RANDOM or INIT.")
            }
        }
        .confirmationDialog("Reset all sound parameters to neutral defaults?",
                            isPresented: $confirmInit, titleVisibility: .visible) {
            Button("Reset (INIT)", role: .destructive) { controller.initializeParameters() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Sends default values for the sound CCs. The recorded buffer is not affected. Undo is available afterwards.")
        }
        .popover(isPresented: $showModMatrix) { SoftwareModMatrixView().environmentObject(controller) }
        .popover(isPresented: $showLocks) { RandomLocksView().environmentObject(controller) }
    }
}

/// One knob with its LED, legend and both layers' values.
private struct KnobCell: View {
    @EnvironmentObject private var controller: StudioController
    let slot: KnobSlot

    var body: some View {
        let shift = controller.shiftActive
        let lfo = controller.lfoSelection
        let active = slot.parameter(shift: shift, lfo: lfo)
        let other = slot.parameter(shift: !shift, lfo: lfo)
        let activeValue = controller.value(active)
        // Knob position follows the live modulation (base + offset); the base is never overwritten.
        let displayedValue = controller.displayValue(active)
        let activeDefinition = ParameterRegistry.definition(active)
        let otherDefinition = ParameterRegistry.definition(other)
        VStack(spacing: 2) {
            HStack(alignment: .center, spacing: 6) {
                KnobView(value: displayedValue, accent: shift ? Theme.ledRed : Theme.ledBlue,
                         onChange: { controller.setValue(active, $0) },
                         onReset: { controller.reset(active) })
                VStack(spacing: 6) {
                    LEDView(color: shift ? Theme.ledRed : (slot.id == 18 ? Theme.lfoColor(lfo) : Theme.ledBlue),
                            level: ValueCodec.normalized(displayedValue))
                    Circle().fill(Theme.originColor(controller.origin(active))).frame(width: 6, height: 6)
                        .help(Theme.originHelp(controller.origin(active)))
                }
            }
            if let ends = slot.endLabels {
                // Hidden, not removed, under SHIFT so the panel never moves under the cursor.
                HStack {
                    Text(ends.low)
                    Spacer()
                    Text(ends.high)
                }
                .font(.system(size: 8, weight: .medium).italic())
                .foregroundStyle(Theme.ink.opacity(0.75))
                .frame(width: 96)
                .opacity(shift ? 0 : 1)
            }
            PanelLabel(primary: slot.primaryLabel, secondary: slot.shiftLabel, highlightSecondary: shift)
            HStack(spacing: 6) {
                Text(ValueCodec.display(activeValue, for: activeDefinition)).fontWeight(.bold)
                Text("\(shift ? "" : "/")\(ValueCodec.display(controller.value(other), for: otherDefinition))")
                    .foregroundStyle(shift ? Theme.ledBlue : Theme.ledRed.opacity(0.85))
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 4)
        .help("\(activeDefinition.name) — CC\(activeDefinition.cc). Other layer: \(otherDefinition.name) CC\(otherDefinition.cc). Drag to change, ⌥ for fine, double-click to reset.")
    }
}

/// Panel page: the hardware panel plus a hint line. The panel keeps its fixed design size and is
/// scaled up uniformly to fill the window; below its natural size the page scrolls instead.
struct PanelPage: View {
    @EnvironmentObject private var controller: StudioController
    @State private var panelSize: CGSize = .zero

    private static let padding: CGFloat = 24
    private static let legendAllowance: CGFloat = 34
    private static let maxScale: CGFloat = 1.8

    var body: some View {
        GeometryReader { proxy in
            let scale = fitScale(in: proxy.size)
            ScrollView([.vertical, .horizontal]) {
                VStack(spacing: 14) {
                    PanelView()
                        .fixedSize()
                        .background(GeometryReader { panel in
                            Color.clear
                                .onAppear { panelSize = panel.size }
                                .onChange(of: panel.size) { _, size in panelSize = size }
                        })
                        .scaleEffect(scale)
                        .frame(width: panelSize.width * scale, height: panelSize.height * scale)
                    HStack(spacing: 16) {
                        legend(.app, "sent by app")
                        legend(.hardware, "from device knob")
                        legend(.unknown, "unknown")
                        Text("The device never reports its full state; values update when you move a knob on it.")
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
                .padding(Self.padding)
                .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
            }
        }
    }

    /// Largest uniform scale (never below 1) at which the panel and legend fit `available`.
    private func fitScale(in available: CGSize) -> CGFloat {
        guard panelSize.width > 0, panelSize.height > 0 else { return 1 }
        let width = (available.width - 2 * Self.padding) / panelSize.width
        let height = (available.height - 2 * Self.padding - Self.legendAllowance) / panelSize.height
        return min(max(min(width, height), 1), Self.maxScale)
    }

    private func legend(_ origin: ValueOrigin, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Theme.originColor(origin)).frame(width: 7, height: 7)
            Text(text)
        }
    }
}
