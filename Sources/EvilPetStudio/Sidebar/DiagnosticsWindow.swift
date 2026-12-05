import EvilPetCore
import SwiftUI

/// Separate MIDI Diagnostics window: endpoint list, manual test sender, channel scanner and a
/// timestamped log of every send result and every received message. Uses its own CoreMIDI
/// client, independent of the main app's engine.
struct DiagnosticsWindow: View {
    static let id = "midi-diagnostics"
    @StateObject private var session = DiagnosticsSession()
    @EnvironmentObject private var controller: StudioController
    @Environment(\.compactChrome) private var compact

    private static let timeFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        // Embedded in the MIDI tab (window or popover) it fills what it is given; the standalone
        // window sets its own minimum size in `EvilPetStudioApp`.
        VSplitView {
            VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                endpointTable.frame(minHeight: compact ? 70 : 130)
                testControls
            }
            .padding(compact ? 8 : 12)
            logTable.frame(minHeight: compact ? 90 : 220)
        }
        .controlSize(compact ? .small : .regular)
        .onAppear {
            // Test the port the app actually uses; several "online" adapters can be listed,
            // including stale CoreMIDI entries with no hardware behind them.
            if let output = controller.connectedOutputID { session.destinationID = output }
        }
    }

    private var endpointTable: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("CoreMIDI endpoints").font(.headline)
                Spacer()
                Button("Rescan") { session.refresh() }
            }
            Table(session.endpoints) {
                TableColumn("Dir") { Text($0.direction).monospaced() }.width(40)
                TableColumn("Name") { Text($0.info.name) }
                TableColumn("Device") { Text($0.info.deviceName ?? "— (virtual)") }
                TableColumn("Unique ID") { Text(String($0.info.uniqueID)).monospaced() }.width(min: 70, ideal: 110)
                TableColumn("Online") { Text($0.info.isOnline ? "yes" : "no") }.width(50)
                TableColumn("Adapter?") { Text($0.info.isLikelyMIDIAdapter && !$0.info.isSoftwarePort ? "MIDI adapter" : "") }.width(90)
            }
        }
    }

    private var testControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Picker("Destination", selection: $session.destinationID) {
                    Text("None").tag(Int32?.none)
                    ForEach(session.endpoints.filter { $0.direction == "OUT" }) { row in
                        Text("\(row.info.name)  [\(row.info.uniqueID)]").tag(Int32?.some(row.info.uniqueID))
                    }
                }
                .frame(minWidth: 200, maxWidth: 340)
                Picker("Channel", selection: $session.channel) {
                    ForEach(1...16, id: \.self) { Text("\($0)").tag(DiagnosticsSession.ChannelChoice.single($0)) }
                    Text("All 1–16").tag(DiagnosticsSession.ChannelChoice.all)
                }
                .frame(width: 140)
                Picker("CC", selection: $session.controller) {
                    ForEach(DiagnosticsSession.testControllers, id: \.cc) { Text($0.name).tag($0.cc) }
                }
                .frame(minWidth: 150, maxWidth: 230)
            }
            HStack(spacing: 10) {
                TextField("Values", text: $session.valuesText).frame(width: 90)
                Picker("API", selection: $session.api) {
                    ForEach(MIDIDiagnostics.SendAPI.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .frame(minWidth: 180, maxWidth: 280)
                Stepper("Interval \(String(format: "%.1f", session.interval)) s", value: $session.interval, in: 0.2...5, step: 0.1)
                    .fixedSize()
            }
            HStack(spacing: 10) {
                Button("Test MIDI") { session.runTest() }.keyboardShortcut(.return, modifiers: [.command])
                Button("Scan ch 1–16") { session.runChannelScan() }
                    .help("Scan channels 1–16 with CC49 20↔110")
                if let running = session.running {
                    ProgressView().controlSize(.small)
                    Text("\(running) running…")
                    Button("Stop") { session.stop() }
                }
                Spacer()
                Button("Clear log") { session.clear() }
            }
            Text("SENT / OK means CoreMIDI accepted the bytes and the adapter transmitted them. The EVIL PET never acknowledges a CC; watch its screen ([...] window for CC49) or listen (CC70). RECEIVED rows appear only if the cable's IN plug is in the PET's MIDI OUT (THRU echo or knob moves).")
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(compact ? 2 : nil)
                .help("SENT / OK means CoreMIDI accepted the bytes and the adapter transmitted them. The EVIL PET never acknowledges a CC; watch its screen ([...] window for CC49) or listen (CC70). RECEIVED rows appear only if the cable's IN plug is in the PET's MIDI OUT (THRU echo or knob moves).")
        }
    }

    private var logTable: some View {
        Table(session.log.reversed()) {
            TableColumn("Time") { Text(Self.timeFormat.string(from: $0.time)).monospaced() }.width(95)
            TableColumn("Kind") { entry in
                Text(entry.kind.rawValue).bold().foregroundStyle(color(entry.kind))
            }
            .width(75)
            TableColumn("Endpoint") { Text($0.endpoint) }.width(min: 60, ideal: 150)
            TableColumn("Ch") { Text($0.channel.map(String.init) ?? "").monospaced() }.width(30)
            TableColumn("Message") { Text($0.detail).monospaced() }
            TableColumn("Bytes") { Text($0.bytes).monospaced() }.width(80)
            TableColumn("Result") { Text($0.result) }.width(min: 80, ideal: 220)
        }
    }

    private func color(_ kind: DiagnosticEntry.Kind) -> Color {
        switch kind {
        case .sent: return .blue
        case .failed: return .red
        case .received: return .green
        case .note: return .secondary
        }
    }
}
