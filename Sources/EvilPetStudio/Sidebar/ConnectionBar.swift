import EvilPetCore
import SwiftUI

/// Always-visible strip: ports, channel, activity LEDs and identify status.
struct ConnectionBar: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 14) {
            Button("MIDI Diagnostics") { openWindow(id: DiagnosticsWindow.id) }
            PortPicker(title: "Out", endpoints: controller.destinations,
                       selected: controller.connectedOutputID) { controller.selectOutput($0) }
            PortPicker(title: "In", endpoints: controller.sources,
                       selected: controller.connectedInputID) { controller.selectInput($0) }
            Stepper(value: $controller.settings.channel, in: MIDISettings.channelRange) {
                Text("Ch \(controller.settings.channel)").monospacedDigit()
            }
            .fixedSize()
            .help("EVIL PET MIDI CHANNEL. Must match the device's MIDI menu (or set the device to ANY).")
            ActivityLights()
            IdentifyStatusView()
            Spacer()
            if controller.settings.useVirtualDevice {
                Text("VIRTUAL DEVICE").font(.caption.bold()).padding(4)
                    .background(.purple.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
            }
            Button { controller.refreshEndpoints() } label: { Image(systemName: "arrow.clockwise") }
                .help("Rescan MIDI ports")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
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
        .frame(width: 230)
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
                Text("Turn a knob on the EVIL PET…").font(.caption)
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
