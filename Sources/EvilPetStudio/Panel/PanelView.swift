import EvilPetCore
import SwiftUI

/// The EVIL PET front panel. Knobs edit the primary layer, or the SHIFT layer while SHIFT is
/// latched/held; each knob also shows its other layer's value so both stay visible.
struct PanelView: View {
    @EnvironmentObject private var controller: StudioController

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

    private var controlsArea: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 16) {
                Keycap(title: "RECORD", cap: Theme.recordCap, ledColor: Theme.ledRed, lit: controller.recordActive,
                       help: "Toggles CC69 Record Enable (documented).") { pressed in
                    if pressed { controller.toggleRecord() }
                }
                Keycap(title: "BYPASS", subtitle: " CC59", lit: controller.bypassActive,
                       enabled: controller.bypassAvailable,
                       help: controller.bypassAvailable
                           ? "Sends CC59 (fw-verified, not in the manual)."
                           : "No documented MIDI command. Enable undocumented CCs in Setup to use CC59.") { pressed in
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
                       help: "Shows and edits the secondary /…* layer (latched). Holding ⇧ works too.") { pressed in
                    if pressed { controller.shiftActive.toggle() }
                }
                AppOnlyCaption(text: "app layer · PET LEDs stay blue")
                Keycap(title: "PLAY", lit: controller.playHeld,
                       help: "Sends MIDI note 60 (= the PLAY key). Latch: \(controller.playLatch ? "on" : "off") — set in Setup.") { pressed in
                    controller.play(pressed: pressed)
                }
            }
        }
        .padding(.top, 10)
    }

    private var functionKeys: some View {
        HStack(spacing: 30) {
            FunctionKey(title: "CLEAR/UP", subtitle: "/init*", enabled: false,
                        help: "Buffer clear / init have no MIDI command (hardware only).") {}
            FunctionKey(title: "RANDOM", subtitle: "/r.mod*", enabled: false,
                        help: "The device's random function has no MIDI command. An app-side randomizer arrives in Phase 4.") {}
            FunctionKey(title: "LFO ASSIGN", subtitle: "/expr*", enabled: false,
                        help: "LFO assignments and expression setup are hardware only.") {}
            VStack(spacing: 4) {
                FunctionKey(title: "LFO SELECT", subtitle: "/clear*", glow: Theme.lfoColor(controller.lfoSelection), enabled: true,
                            help: "Chooses which LFO the LFO SPEED/type knob addresses in the app (CC76–78 / 81–83). Does not change the device's own selection.") {
                    controller.cycleLFO()
                }
                HStack(spacing: 6) {
                    ForEach(LFOSelection.allCases, id: \.self) { lfo in
                        LEDView(color: Theme.lfoColor(lfo), level: controller.lfoSelection == lfo ? 1 : 0.05, size: 8)
                    }
                }
                AppOnlyCaption(text: "knob → LFO \(controller.lfoSelection.rawValue) · CC\(ParameterRegistry.definition(controller.lfoSelection.speed).cc)")
            }
        }
    }
}

/// Note under keys whose state lives only in the app: MIDI has no SHIFT or LFO SELECT
/// command, so the PET's own key state cannot follow (fw 1.63 CC table).
private struct AppOnlyCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(Theme.ink.opacity(0.6))
            .help("SHIFT and LFO SELECT have no MIDI command. The app sends the secondary CCs (e.g. /spread* = CC42) or the selected LFO's CCs directly, so the PET's values change while its own SHIFT key and LFO LEDs stay as they are.")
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
        let activeDefinition = ParameterRegistry.definition(active)
        let otherDefinition = ParameterRegistry.definition(other)
        VStack(spacing: 2) {
            HStack(alignment: .center, spacing: 6) {
                KnobView(value: activeValue, accent: shift ? Theme.ledRed : Theme.ledBlue,
                         onChange: { controller.setValue(active, $0) },
                         onReset: { controller.reset(active) })
                VStack(spacing: 6) {
                    LEDView(color: shift ? Theme.ledRed : (slot.id == 18 ? Theme.lfoColor(lfo) : Theme.ledBlue),
                            level: ValueCodec.normalized(activeValue))
                    Circle().fill(Theme.originColor(controller.origin(active))).frame(width: 6, height: 6)
                        .help(Theme.originHelp(controller.origin(active)))
                }
            }
            // Always laid out (hidden under SHIFT) so the panel never shifts under the cursor.
            HStack {
                Text(slot.endLabels?.low ?? " ")
                Spacer()
                Text(slot.endLabels?.high ?? " ")
            }
            .font(.system(size: 8, weight: .medium).italic())
            .foregroundStyle(Theme.ink.opacity(0.75))
            .frame(width: 96)
            .opacity(shift ? 0 : 1)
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

/// Panel page: the hardware panel plus a hint line.
struct PanelPage: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        ScrollView([.vertical, .horizontal]) {
            VStack(spacing: 14) {
                PanelView()
                HStack(spacing: 16) {
                    legend(.app, "sent by app")
                    legend(.hardware, "from device knob")
                    legend(.unknown, "unknown")
                    Text("The device never reports its full state; values update when you move a knob on it.")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
            .padding(24)
        }
    }

    private func legend(_ origin: ValueOrigin, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Theme.originColor(origin)).frame(width: 7, height: 7)
            Text(text)
        }
    }
}
