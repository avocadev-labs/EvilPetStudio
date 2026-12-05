import EvilPetCore
import SwiftUI

/// The panel's six knob columns. As on the hardware, the lower section sits on the same columns:
/// RECORD/BYPASS under POSITION, the four function keys under SIZE…SATURATOR, SHIFT/PLAY under MIX.
enum PanelGrid {
    static let width: CGFloat = 900
    static let inset: CGFloat = 22
    static let columns = 6
    static var column: CGFloat { (width - 2 * inset) / CGFloat(columns) }
}

extension VerticalAlignment {
    private enum OLEDCentre: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat { dimensions[VerticalAlignment.center] }
    }

    /// The OLED's vertical centre; the encoder knob is level with it, as on the hardware.
    static let oledCentre = VerticalAlignment(OLEDCentre.self)
}

/// The EVIL PET front panel. Knobs edit the primary layer, or the SHIFT layer while SHIFT is
/// latched/held; each knob also shows its other layer's value so both stay visible.
struct PanelView: View {
    @EnvironmentObject private var controller: StudioController
    @State private var showModMatrix = false
    @State private var showLocks = false

    /// Connected / unverified / disconnected, from CoreMIDI port state and MIDI heard from the PET.
    private var status: ConnectionPresence.HardwareStatus { controller.presence.hardwareStatus }
    private var palette: PanelPalette { .palette(for: status) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            knobRow(PanelLayout.topRow)
            Rectangle().fill(palette.ink.opacity(0.6)).frame(height: 1).padding(.vertical, 4)
            knobRow(PanelLayout.bottomRow)
            Rectangle().fill(palette.ink.opacity(0.6)).frame(height: 1).padding(.vertical, 4)
            controlsArea
        }
        .padding(PanelGrid.inset)
        .frame(width: PanelGrid.width)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [palette.enclosure, palette.enclosureEdge], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
        )
        // Always mounted: it owns LFO ASSIGN's mouse handling. The existing lines only show after
        // a click on LFO ASSIGN, so the panel stays clean otherwise.
        .overlayPreferenceValue(PanelAnchorKey.self) { anchors in
            AssignmentOverlay(anchors: anchors) { lfoMenu }
        }
        // The status line and connection note live in the bottom margin so the OLED sits low, as on the hardware.
        .overlay(alignment: .bottom) {
            HStack(spacing: 12) {
                functionStatusLine
                connectionTag
            }
            .padding(.horizontal, PanelGrid.inset)
            .padding(.bottom, 2)
        }
        .environment(\.panelPalette, palette)
        .animation(.easeInOut(duration: 0.3), value: status)
    }

    /// Small engraved note in the bottom margin; nothing while the PET is connected. UNVERIFIED is
    /// only this note: the colours follow the adapter alone.
    @ViewBuilder private var connectionTag: some View {
        switch status {
        case .connected:
            EmptyView()
        case .unverified:
            tag("UNVERIFIED · ADAPTER CONNECTED, EVIL PET NOT HEARD YET",
                help: "The USB-MIDI adapter is online but nothing has come back from the EVIL PET since it connected. "
                    + "Move a knob on the PET (or send from the app and get the THRU echo) to verify it. Silence alone never counts as disconnected.")
        case .disconnected:
            tag("DISCONNECTED · NO USB-MIDI ADAPTER",
                help: "CoreMIDI reports the EVIL PET's USB-MIDI adapter offline. The panel returns to full colour as soon as the adapter is back.")
        }
    }

    private func tag(_ text: String, help: String) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .heavy))
            .tracking(1.2)
            .foregroundStyle(palette.ink.opacity(0.75))
            .help(help)
            .transition(.opacity)
    }

    private func knobRow(_ slots: [KnobSlot]) -> some View {
        HStack(spacing: 0) {
            ForEach(slots) { slot in
                KnobCell(slot: slot)
                    .frame(maxWidth: .infinity)
                if PanelLayout.dividerAfter.contains(slot.id) {
                    Rectangle().fill(palette.ink.opacity(0.6)).frame(width: 1, height: 120)
                }
            }
        }
    }

    /// Keycap for a level-CC key (RECORD, BYPASS, PLAY). LED: green = confirmed ON, grey = confirmed
    /// OFF, amber = sent / aligned but unconfirmed, dark "?" = unknown. Right-click to align or send.
    /// `wire` names what the key sends (e.g. "CC69"); the trailing mark is the key's STATE
    /// (✓ confirmed, ? unknown or unconfirmed), not doubt about the mapping.
    private func levelKey(_ key: PanelKey, title: String, wire: String, cap: KeycapStyle = .white,
                          help: String, onPress: @escaping (Bool) -> Void) -> some View {
        let reading = controller.keyState(key)
        let color = KeyStateIndicatorStyle.color(reading.indicator)
        return Keycap(title: title, subtitle: " \(wire) \(KeyStateIndicatorStyle.label(reading.indicator))", cap: cap,
                      ledColor: color ?? .clear, lit: color != nil,
                      help: "\(help)\n\(KeyStateIndicatorStyle.explanation(reading))\nRight-click: align with the hardware or send ON / OFF.",
                      onPress: onPress)
            .contextMenu { KeyStateMenu(key: key) }
    }

    /// Forgets PLAY / RECORD / BYPASS assumptions. Sends nothing: the EVIL PET cannot be queried.
    private var resyncButton: some View {
        Button {
            controller.resyncKeyStates()
        } label: {
            HStack(spacing: 4) {
                Label("RESYNC", systemImage: "arrow.triangle.2.circlepath").font(.system(size: 9, weight: .bold))
                Text(EditorShortcut.resyncLetter)
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 3)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(palette.ink.opacity(0.4), lineWidth: 0.5))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.ink.opacity(0.75))
        .help("Resync (key R): the EVIL PET has no way to report its state on request, so this sets PLAY, RECORD and "
            + "BYPASS to UNKNOWN and sends nothing. Then press a key on the hardware (it reports PLAY / BYPASS), "
            + "or right-click a key to align it with what the hardware shows.")
    }

    private var controlsArea: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 14) {
                levelKey(.record, title: "RECORD", wire: "CC69", cap: .record,
                         help: "CC69 RECORD ENABLE (manual chart: 0…63 = OFF, 64…127 = ON).") { pressed in
                    if pressed { controller.toggleRecord() }
                }
                levelKey(.bypass, title: "BYPASS", wire: "CC59",
                         help: "CC59 BYPASS ENABLE (manual chart: 0…63 = OFF, 64…127 = ON).") { pressed in
                    if pressed { controller.toggleBypass() }
                }
                resyncButton
            }
            .frame(width: PanelGrid.column)
            VStack(alignment: .leading, spacing: 4) {
                functionKeys
                displaySection
            }
            .frame(width: PanelGrid.column * 4, alignment: .leading)
            VStack(spacing: 14) {
                Keycap(title: "SHIFT", subtitle: "/*", ledColor: Theme.ledRed, lit: controller.shiftActive,
                       help: "Editor-only secondary /…* layer: click to latch, or hold the LEFT Shift key (right Shift is ignored). "
                           + "There is no MIDI command for SHIFT, so the device's SHIFT LED does not follow.") { pressed in
                    if pressed { controller.shiftLatched.toggle() }
                }
                CardSlotView()
                levelKey(.play, title: "PLAY", wire: controller.settings.playbackMethod.wireLabel,
                         help: "PLAY sends \(controller.settings.playbackMethod.title). "
                             + controller.settings.playbackMethod.setupHint
                             + " Latch: \(controller.playLatch ? "on" : "off"). Both are set in Setup. SPACE starts / stops PLAY.") { pressed in
                    controller.play(pressed: pressed)
                }
            }
            .frame(width: PanelGrid.column)
        }
        .padding(.top, 8)
    }

    /// EVIL PET over the OLED, starting at the CLEAR/UP cap's left edge; the encoder level with the
    /// OLED, its right edge on the LFO SELECT column centre (hardware proportions).
    private var displaySection: some View {
        HStack(alignment: .oledCentre, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("EVIL PET").font(.system(size: 44, weight: .heavy).width(.condensed)).foregroundStyle(palette.ink)
                OLEDView()
                    .alignmentGuide(.oledCentre) { $0[VerticalAlignment.center] }
                Text("G R A N U L A R    P R O C E S S O R").font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(palette.ink.opacity(0.75))
                    .frame(width: OLEDView.size.width)
            }
            Spacer(minLength: 0)
            EncoderView()
        }
        .padding(.leading, (PanelGrid.column - FunctionKey.capSize) / 2)
        .frame(width: PanelGrid.column * 3.5)
    }

    /// LFO ASSIGN's right-click menu: pick the software LFO (checkmark = selected), or open its settings.
    @ViewBuilder private var lfoMenu: some View {
        ForEach(LFOSelection.allCases, id: \.self) { lfo in
            Toggle("LFO \(lfo.rawValue)", isOn: Binding(
                get: { controller.lfoSelection == lfo },
                set: { if $0 { controller.lfoSelection = lfo } }))
        }
        Divider()
        Button("LFO Settings…") { showModMatrix = true }
    }

    private var functionKeys: some View {
        HStack(alignment: .top, spacing: 0) {
                FunctionKey(title: "CLEAR/UP", subtitle: "/init*", enabled: true,
                            help: "Hold 1 s = delete the sample: PET only, no MIDI command exists, so the editor sends nothing.\n"
                                + "SHIFT + hold 1 s = clear every software LFO assignment; SHIFT + hold again restores them.\n"
                                + "Right-click for INIT (software): default CCs for both layers.",
                            shiftActive: controller.shiftActive, holdMatters: { _ in true }) { controller.press(.clear, $0) }
                    .frame(width: PanelGrid.column)
                    .contextMenu {
                        Button("INIT (software)") { controller.perform(.initParameters) }
                        Button("Undo last function") { controller.undoFunction() }.disabled(!controller.canUndoFunction)
                    }
                FunctionKey(title: "RANDOM", subtitle: "/r.mod*", enabled: true,
                            help: "RANDOM (software): random CCs for the knobs except MIX and /VOLUME*, with undo.\n"
                                + "SHIFT + RANDOM = R.MOD (software): random assignments for the selected software LFO, with undo.\n"
                                + "Not the PET's own RANDOM, which cannot be triggered over MIDI. Right-click for locks.",
                            shiftActive: controller.shiftActive) { controller.press(.random, $0) }
                    .frame(width: PanelGrid.column)
                    .contextMenu {
                        Button("Undo last function") { controller.undoFunction() }.disabled(!controller.canUndoFunction)
                        Button("Configure parameter locks…") { showLocks = true }
                    }
                FunctionKey(title: "LFO ASSIGN", subtitle: "/expr*", glow: Theme.ledPink, enabled: true,
                            help: "Drag to a knob: assign the selected software LFO (sent as MIDI CC), then set its depth. Hold left Shift for the /…* parameter.\n"
                                + "Click: show / hide every modulation line.\n"
                                + "Right-click: choose LFO 1 / 2 / 3, or open LFO Settings.\n"
                                + "SHIFT + hold 1 s = EXPR: expression (CC1) panel.\n"
                                + "The PET's own LFO assignments cannot be read or edited over MIDI.",
                            shiftActive: controller.shiftActive, holdMatters: { $0 }, anchorID: .assignHandle) { controller.press(.lfoAssign, $0) }
                    .frame(width: PanelGrid.column)
                    .contextMenu { lfoMenu }
                    .popover(isPresented: $controller.expressionPanelOpen) { ExpressionPanelView().environmentObject(controller) }
                FunctionKey(title: "LFO SELECT", subtitle: "/clear*", glow: Theme.lfoColor(controller.lfoSelection), enabled: true,
                                help: "Click: select LFO 1 / 2 / 3 for the LFO SPEED knob (CC76–78 / 81–83) and for software modulation.\n"
                                    + "SHIFT + hold 1 s = CLEAR the selected software LFO's assignments (with undo).\n"
                                    + "The PET's own LFO selection cannot be set over MIDI.",
                                shiftActive: controller.shiftActive, holdMatters: { $0 }) { controller.press(.lfoSelect, $0) }
                    .frame(width: PanelGrid.column)
                    // Hangs below the key without taking row height, so EVIL PET sits right under the caps.
                    .overlay(alignment: .bottom) { lfoSelectLEDs.alignmentGuide(.bottom) { $0[.top] - 4 } }
        }
        // The thin line that joins the four buttons on the panel, cap centre to cap centre.
        .background(alignment: .topLeading) {
            Rectangle().fill(palette.ink.opacity(0.7)).frame(height: 1).padding(.top, 52).padding(.horizontal, PanelGrid.column / 2)
        }
        .popover(isPresented: $showModMatrix) { SoftwareModMatrixView().environmentObject(controller) }
        .popover(isPresented: $showLocks) { RandomLocksView().environmentObject(controller) }
    }

    /// The three LFO LEDs under LFO SELECT, and the LFO last seen from the PET.
    private var lfoSelectLEDs: some View {
        VStack(spacing: 4) {
            ZStack {
                Rectangle().fill(palette.ink.opacity(0.7)).frame(width: 3 * LEDSize.lfoSelect + 2 * 11, height: 1)
                HStack(spacing: 11) {
                    ForEach(LFOSelection.allCases, id: \.self) { lfo in
                        LEDView(color: Theme.lfoColor(lfo), level: controller.lfoSelection == lfo ? 1 : 0.05, size: LEDSize.lfoSelect,
                                tintedRim: true)
                    }
                }
            }
            Text(controller.hardwareLFOSeen.map { "PET: LFO \($0.rawValue)" } ?? "PET: ?")
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.ink.opacity(0.7))
                .help(controller.hardwareLFOSeen == nil
                      ? "The PET does not report LFO SELECT presses. Its selection shows here once you turn its LFO SPEED / type knob."
                      : "Seen from the PET's LFO SPEED / type knob CC. It may have changed since (LFO SELECT presses are not reported).")
        }
    }

    /// One fixed-height line: what the last function press did (and whether anything reached the
    /// PET); in assign mode, the drag hint. LFO choice and LFO Settings live in LFO ASSIGN's
    /// right-click menu, so there is no assign toolbar.
    private var functionStatusLine: some View {
        HStack(spacing: 8) {
            Text(controller.functionStatus ?? " ")
                .font(.system(size: 9)).foregroundStyle(palette.ink.opacity(0.75))
                .lineLimit(1).truncationMode(.tail)
                .help(controller.functionStatus ?? "")
            if controller.canUndoFunction {
                Button("Undo") { controller.undoFunction() }
                    .controlSize(.mini)
                    .help("Restore what the last RANDOM, INIT, R.MOD or LFO CLEAR changed.")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 18, maxHeight: 18, alignment: .leading)
    }
}

/// One knob with its LED, legend and both layers' values.
private struct KnobCell: View {
    @EnvironmentObject private var controller: StudioController
    let slot: KnobSlot
    @Environment(\.panelPalette) private var palette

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
            // LED at the knob's upper right, as on the hardware; a tiny origin mark at lower right.
            KnobView(value: displayedValue, accent: shift ? Theme.ledRed : Theme.ledBlue,
                     onChange: { controller.setValue(active, $0) },
                     onReset: { controller.reset(active) })
                .anchorPreference(key: PanelAnchorKey.self, value: .center) { [.knob(slot.id): $0] }
                .overlay(alignment: .topTrailing) {
                    modulationLED(displayedValue: displayedValue, lfo: lfo)
                        .offset(x: 22, y: 4)
                }
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(Theme.originColor(controller.origin(active))).frame(width: 4, height: 4)
                        .offset(x: 12, y: -4)
                        .help(Theme.originHelp(controller.origin(active)))
                }
                .frame(width: 132)
            if let ends = slot.endLabels {
                // Hidden, not removed, under SHIFT so the panel never moves under the cursor.
                HStack {
                    Text(ends.low)
                    Spacer()
                    Text(ends.high)
                }
                .font(.system(size: 8, weight: .medium).italic())
                .foregroundStyle(palette.ink.opacity(0.75))
                .frame(width: 96)
                .opacity(shift ? 0 : 1)
            }
            PanelLabel(primary: slot.primaryLabel, secondary: slot.shiftLabel, highlightSecondary: shift)
            HStack(spacing: 6) {
                Text(ValueCodec.display(activeValue, for: activeDefinition)).fontWeight(.bold)
                Text("\(shift ? "" : "/")\(ValueCodec.display(controller.value(other), for: otherDefinition))")
                    .foregroundStyle(palette.printed(shift ? Theme.ledBlue : Theme.ledRed.opacity(0.85)))
            }
            // One line, always: a long LFO type ("Fluctuating Random") must not wrap and lift this knob above its row.
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: 132)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(palette.ink)
        }
        .padding(.vertical, 4)
        .help("\(activeDefinition.name) — CC\(activeDefinition.cc). Other layer: \(otherDefinition.name) CC\(otherDefinition.cc). Drag to change, ⌥ for fine, double-click to reset.")
    }

    /// The LFO SPEED knob's LED shows the selected LFO and its value; every other knob's LED shows
    /// what the selected software LFO modulates on it (saved assignments, independent of SHIFT).
    @ViewBuilder private func modulationLED(displayedValue: UInt8, lfo: LFOSelection) -> some View {
        if slot.id == PanelLayout.lfoSpeedSlotID {
            LEDView(color: controller.shiftActive ? Theme.ledRed : Theme.lfoColor(lfo),
                    level: ValueCodec.normalized(displayedValue))
        } else {
            let indicator = ModulationIndicator.of(slot, in: controller.softwareLFOs[controller.selectedSoftwareLFO])
            ModulationLEDView(indicator: indicator)
                .help(Self.modulationHelp(indicator, lfo: controller.selectedSoftwareLFO + 1))
        }
    }

    private static func modulationHelp(_ indicator: ModulationIndicator, lfo: Int) -> String {
        switch indicator {
        case .none: return "Software LFO \(lfo): not modulating this knob."
        case .primary: return "Software LFO \(lfo) modulates the primary parameter (blue)."
        case .secondary: return "Software LFO \(lfo) modulates the SHIFT /…* parameter (red)."
        case .both: return "Software LFO \(lfo) modulates both parameters (blue = primary, red = SHIFT)."
        }
    }
}

/// Panel page: the hardware panel at its 1:1 design size with a tight margin; the editor window
/// is sized to hug it (`PanelPageSizeKey`). It is never stretched: a larger window (zoom,
/// fullscreen) centres it, a smaller one scales it down, and below 50 % the page scrolls.
/// The EVLPT popover has a fixed size, so there the panel is scaled to fit and the legend sits below it.
struct PanelPage: View {
    @EnvironmentObject private var controller: StudioController
    @State private var panelSize: CGSize = .zero
    @Environment(\.compactChrome) private var compact

    /// Margin around the panel in the window; the origin legend lives in the tab bar there.
    private static let padding: CGFloat = 12
    /// The EVLPT popover has a fixed size: tight margins, and the panel always fits (never scrolls).
    private static let compactPadding: CGFloat = 6
    private static let compactLegendAllowance: CGFloat = 22
    private static let minScale: CGFloat = 0.5

    var body: some View {
        GeometryReader { proxy in
            let scale = fitScale(in: proxy.size)
            ScrollView(compact ? [] : [.vertical, .horizontal]) {
                VStack(spacing: 6) {
                    PanelView()
                        .fixedSize()
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { panelSize = $0 }
                        .environment(\.panelScale, scale)
                        .scaleEffect(scale)
                        .frame(width: panelSize.width * scale, height: panelSize.height * scale)
                    if compact { ValueOriginLegend() }
                }
                .padding(pagePadding)
                .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
            }
        }
        .preference(key: PanelPageSizeKey.self, value: naturalSize)
    }

    /// Page size that shows the panel at exactly 1:1 with `padding` all round.
    private var naturalSize: CGSize {
        guard panelSize != .zero, !compact else { return .zero }
        return CGSize(width: (panelSize.width + 2 * Self.padding).rounded(.up),
                      height: (panelSize.height + 2 * Self.padding).rounded(.up))
    }

    /// Largest uniform scale at which the panel fits `available`: at most 1:1 in the window (0.5 floor),
    /// unbounded in the popover.
    private func fitScale(in available: CGSize) -> CGFloat {
        guard panelSize.width > 0, panelSize.height > 0 else { return 1 }
        let legend = compact ? Self.compactLegendAllowance : 0
        let width = (available.width - 2 * pagePadding) / panelSize.width
        let height = (available.height - 2 * pagePadding - legend) / panelSize.height
        if compact { return min(width, height) }
        return min(max(min(width, height), Self.minScale), 1)
    }

    private var pagePadding: CGFloat { compact ? Self.compactPadding : Self.padding }
}

/// Key for the knob value-origin dots (sent by app / from device knob / unknown).
struct ValueOriginLegend: View {
    var body: some View {
        HStack(spacing: 12) {
            item(.app, "sent by app")
            item(.hardware, "from device")
            item(.unknown, "unknown")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize()
        .help("Where each knob's value came from. The device never reports its full state; values update when you move a knob on it.")
    }

    private func item(_ origin: ValueOrigin, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Theme.originColor(origin)).frame(width: 7, height: 7)
            Text(text)
        }
    }
}
