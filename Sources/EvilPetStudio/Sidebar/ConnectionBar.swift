import EvilPetCore
import SwiftUI

/// MIDI tab header: connection, channel, device status and diagnostics. Lives only in the MIDI tab;
/// connection and reconnection keep running in the background whichever tab is open.
struct MIDIConnectionPanel: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.compactChrome) private var compact

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 8 : 12) {
            section("MIDI Connection") {
                PortPicker(title: "Out", endpoints: controller.destinations,
                           selected: controller.connectedOutputID) { controller.selectOutput($0) }
                PortPicker(title: "In", endpoints: controller.sources,
                           selected: controller.connectedInputID) { controller.selectInput($0) }
                HStack(spacing: 6) {
                    Button { controller.refreshEndpoints() } label: { Label("Rescan", systemImage: "arrow.clockwise") }
                        .help("Rescan MIDI ports")
                    Button { openWindow(id: DiagnosticsWindow.id) } label: { Label("Diagnostics", systemImage: "macwindow") }
                        .help("Open the separate MIDI Diagnostics window")
                    if controller.settings.useVirtualDevice {
                        Text("VIRTUAL").font(.caption.bold()).padding(3)
                            .background(.purple.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                            .help("Virtual EVIL PET (no hardware)")
                    }
                }
            }
            .frame(maxWidth: 300)
            section("Channel") {
                Stepper(value: $controller.settings.channel, in: MIDISettings.channelRange) {
                    Text("Ch \(controller.settings.channel)").monospacedDigit()
                }
                .fixedSize()
                .help("EVIL PET MIDI CHANNEL. Must match the device's MIDI menu (or set the device to ANY).")
            }
            .fixedSize(horizontal: true, vertical: false)
            section("Device Status") {
                PresenceView(compact: compact)
                HStack(spacing: 12) {
                    ActivityLights()
                    IdentifyStatusView()
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
        }
        .controlSize(compact ? .small : .regular)
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.vertical, compact ? 8 : 10)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: compact ? 6 : 8) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
    }
}

struct PortPicker: View {
    let title: String
    let endpoints: [MIDIEndpointInfo]
    let selected: Int32?
    let onSelect: (MIDIEndpointInfo?) -> Void

    var body: some View {
        Picker(title, selection: Binding(get: { selected ?? 0 }, set: { id in
            onSelect(endpoints.first { $0.uniqueID == id })
        })) {
            Text("None").tag(Int32(0))
            ForEach(endpoints) { endpoint in
                Text(label(endpoint)).tag(endpoint.uniqueID)
            }
        }
        .frame(minWidth: 150, maxWidth: 260)
    }

    private func label(_ endpoint: MIDIEndpointInfo) -> String {
        var text = endpoint.name
        if endpoint.isLikelyMIDIAdapter, !endpoint.isSoftwarePort { text += "  · MIDI adapter" }
        if !endpoint.isOnline { text += "  (offline)" }
        return text
    }
}

/// TX/RX LEDs that flash on MIDI traffic.
struct ActivityLights: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { context in
            HStack(spacing: 8) {
                light("TX", controller.lastTransmit, now: context.date, color: Theme.ledBlue)
                light("RX", controller.lastReceive, now: context.date, color: .green)
            }
        }
    }

    private func light(_ title: String, _ last: Date?, now: Date, color: Color) -> some View {
        let lit = last.map { now.timeIntervalSince($0) < 0.12 } ?? false
        return HStack(spacing: 4) {
            Circle().fill(lit ? color : color.opacity(0.18)).frame(width: 9, height: 9)
                .shadow(color: lit ? color : .clear, radius: 4)
            Text(title).font(.caption2.monospaced())
        }
    }
}

struct IdentifyStatusView: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        switch controller.identifyStatus {
        case .idle:
            Button("Identify") { controller.identifyEvilPet() }
                .help("Listen on all ports; turn any EVIL PET knob to select its cable and channel.")
                .disabled(controller.settings.useVirtualDevice)
        case .listening:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Turn a knob…").font(.caption).lineLimit(1)
                    .help("Turn any knob on the EVIL PET")
                Button("Cancel") { controller.cancelIdentify() }
            }
        case .timedOut:
            Button("No knob heard — retry") { controller.identifyEvilPet() }
                .help("Check SEND CC is ON and the cable's IN plug is in the EVIL PET's MIDI OUT.")
        case .found(let port, let channel):
            Label("\(port) · ch \(channel)", systemImage: "checkmark.circle.fill")
                .font(.caption).foregroundStyle(.green)
                .onTapGesture { controller.identifyEvilPet() }
        }
    }
}
