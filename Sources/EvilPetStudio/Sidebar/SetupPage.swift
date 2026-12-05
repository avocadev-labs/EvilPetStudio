import EvilPetCore
import SwiftUI

/// Connection settings, bring-up tests, statistics and the virtual device.
struct SetupPage: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.compactChrome) private var compact

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                SectionCard(title: "Connection") { connection }
                SectionCard(title: "Bring-up tests") { tests }
                SectionCard(title: "Timing & feedback-loop guard") { timing }
                SectionCard(title: "Statistics") { statistics }
                SectionCard(title: "Audio input meter (OLED)") { AudioMeterSettingsView() }
                if controller.settings.useVirtualDevice {
                    SectionCard(title: "Virtual EVIL PET") { VirtualDevicePanel() }
                }
                SectionCard(title: "Hardware checklist") { checklist }
            }
            .padding(compact ? 10 : 16)
            .frame(maxWidth: 900, alignment: .leading)
            .controlSize(compact ? .small : .regular)
            .font(compact ? .callout : .body)
        }
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = controller.transportError {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            Text("Output: \(controller.connectedOutputName ?? "none")   ·   Input: \(controller.connectedInputName ?? "none")")
                .font(.callout.monospaced())
            HStack {
                Button("Identify EVIL PET (turn a knob)") { controller.identifyEvilPet() }
                    .disabled(controller.settings.useVirtualDevice)
                Text("Listens on every port; the first EVIL PET knob CC selects that cable's IN and OUT and the channel.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Accept incoming CCs on any channel", isOn: $controller.settings.receiveAnyChannel)
            Toggle("Reconnect saved ports automatically", isOn: $controller.settings.autoReconnect)
            Toggle("Use virtual EVIL PET (no hardware)", isOn: $controller.settings.useVirtualDevice)
            Toggle("Enable undocumented CC97 RADIO (fw-verified, hardware-untested)",
                   isOn: $controller.settings.enableReservedCCs)
            playbackSetup
            Toggle("PLAY key latches (tap on / tap off)", isOn: $controller.playLatch)
            if controller.settings.playbackMethod.usesPlayNote {
                Stepper("PLAY velocity: \(controller.settings.playVelocity)", value: $controller.settings.playVelocity, in: 1...127)
                    .fixedSize()
            }
            Toggle("Send MIDI Clock (24 PPQN) — the device's LFO CLOCK can be set to MIDI",
                   isOn: $controller.settings.sendMidiClock)
            if controller.settings.sendMidiClock {
                Stepper("Clock tempo: \(Int(controller.settings.clockBPM)) BPM",
                        value: $controller.settings.clockBPM, in: 20...300, step: 1)
                    .fixedSize()
                Text(controller.clockRunning ? "Clock running (not sample-accurate)" : "Clock stopped")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// PLAY method picker. The PET reports neither its firmware version nor RX TRANSPORT, so the
    /// user picks; the hint says what must be set on the hardware.
    private var playbackSetup: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("PLAY sends", selection: $controller.settings.playbackMethod) {
                ForEach(PlaybackMethod.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .fixedSize()
            Label(controller.settings.playbackMethod.setupHint, systemImage: "info.circle")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var tests: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("CC49 POSITION test: 0 → 64 → 127") { controller.runPositionTest() }
                Text("Watch the [...] window on the OLED move left, centre, right (1 s apart).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Send all values") { controller.sendAllValues() }
                Text("Takes control of every parameter with the app's values.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Panic") { controller.panic() }
                Text("STOP (\(controller.settings.playbackMethod.wireLabel)), note 60 off, All Notes Off (CC123), All Sound Off (CC120).").font(.caption).foregroundStyle(.secondary)
            }
            if !controller.heardChannels.isEmpty {
                HStack {
                    Text("EVIL PET CCs heard on: " + controller.heardChannels.sorted { $0.key < $1.key }
                        .map { "ch \($0.key + 1) ×\($0.value)" }.joined(separator: ", "))
                    Button("Use this channel") { controller.adoptHeardChannel() }
                }
                .font(.callout)
            }
        }
    }

    private var timing: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("CC throttle: \(Int(controller.settings.throttleMilliseconds)) ms per controller").frame(width: compact ? 220 : 280, alignment: .leading)
                Slider(value: $controller.settings.throttleMilliseconds, in: MIDISettings.throttleRange, step: 1)
            }
            HStack {
                Text("Echo window: \(Int(controller.settings.echoWindowMilliseconds)) ms").frame(width: compact ? 220 : 280, alignment: .leading)
                Slider(value: $controller.settings.echoWindowMilliseconds, in: MIDISettings.echoWindowRange, step: 10)
            }
            Text("Incoming CCs identical to one the app sent within the echo window are THRU echoes and are dropped. Received CCs are never re-transmitted.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var statistics: some View {
        let stats = controller.statistics
        return VStack(alignment: .leading, spacing: 6) {
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 4) {
                GridRow { Text("Sent"); Text("\(stats.sent)"); Text("Received"); Text("\(stats.received)") }
                GridRow { Text("Echoes dropped"); Text("\(stats.echoesSuppressed)"); Text("Coalesced by throttle"); Text("\(stats.coalesced)") }
                GridRow { Text("Other channel"); Text("\(stats.ignoredChannel)"); Text("Unmapped CC"); Text("\(stats.unmappedCC)") }
                GridRow { Text("Send failures"); Text("\(stats.sendFailures)"); Text("Clock ticks in"); Text("\(stats.clockTicks)") }
            }
            .font(.callout.monospacedDigit())
            Button("Reset counters") { controller.resetDiagnostics() }
        }
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Self.checklistItems, id: \.self) { Text("• " + $0).font(.callout) }
        }
    }

    static let checklistItems = [
        "Cable OUT plug (often labelled OUT or 'to MIDI IN') → EVIL PET MIDI IN; cable IN plug → EVIL PET MIDI OUT.",
        "EVIL PET MENU › MIDI: RECEIVE CC = ON, SEND CC = ON, MIDI MODE = MIDI.",
        "MIDI CHANNEL on the device = the app's channel (or ANY). With ANY the device transmits on channel 1.",
        "PLAY sends = MIDI Start / Stop: firmware 1.72+ and EVIL PET MENU › MIDI › RX TRANSPORT = ON.",
        "No response at all: CoreMIDI may accept data even when nothing is plugged in; check the cable LEDs if it has any.",
        "Knob moves don't show up: SEND CC is off, or the cable's IN plug is not in the device's MIDI OUT.",
    ]
}

/// Simulates hardware knob moves on the virtual device.
private struct VirtualDevicePanel: View {
    @EnvironmentObject private var controller: StudioController
    @State private var parameter: ParameterID = .position
    @State private var value: Double = 64
    @State private var thru = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Device MIDI THRU (echoes every message back)", isOn: $thru)
                .onChange(of: thru) { _, on in controller.virtualEvilPet.thruEnabled = on }
            HStack {
                Picker("Knob", selection: $parameter) {
                    ForEach(PanelLayout.panelParameters.sorted { $0.rawValue < $1.rawValue }, id: \.self) {
                        Text(ParameterRegistry.definition($0).name).tag($0)
                    }
                }
                .frame(maxWidth: 240)
                Slider(value: $value, in: 0...127, step: 1)
                Button("Turn hardware knob") { controller.virtualEvilPet.turnKnob(parameter, to: UInt8(value)) }
            }
            Text("The virtual device sends the CC exactly as the real one does when its knob moves.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
