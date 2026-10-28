import EvilPetCore
import SwiftUI

/// The popup shown when the menu-bar item is clicked. Lists connection and playback status,
/// recent MIDI activity, and the required actions. No audio input is used.
struct MenuBarContentView: View {
    @ObservedObject var controller: StudioController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            playbackRow
            connectionRows
            Divider()
            activitySection
            Divider()
            actions
        }
        .padding(12)
        .frame(width: 300)
    }

    private var status: MenuBarStatus { MenuBarStatus(controller: controller) }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: MenuBarIcon.image()).renderingMode(.template)
            Text("EVLPT").font(.headline)
            Spacer()
            Circle().fill(status.color).frame(width: 8, height: 8)
            Text(status.text).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var playbackRow: some View {
        HStack {
            Label {
                Text(playbackText)
            } icon: {
                Image(systemName: controller.playbackActive ? "play.fill" : "stop.fill")
                    .foregroundStyle(controller.playbackActive ? .green : .secondary)
            }
            Spacer()
            if controller.isLearningPlay {
                Button("Cancel") { controller.cancelLearnPlay() }
            } else {
                Button(controller.settings.learnedPlay == nil ? "Learn PLAY…" : "Relearn") {
                    controller.beginLearnPlay()
                }
            }
        }
        .font(.callout)
    }

    private var playbackText: String {
        if controller.isLearningPlay { return "Press PLAY on the EVIL PET…" }
        if controller.settings.learnedPlay == nil { return "PLAY not learned" }
        return controller.playbackActive ? "Playing" : "Stopped"
    }

    private var connectionRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            endpointRow("Input", name: controller.connectedInputName, connected: controller.connectedInputID != nil)
            endpointRow("Output", name: controller.connectedOutputName, connected: controller.connectedOutputID != nil)
            if let trigger = controller.settings.learnedPlay {
                Text("PLAY = \(trigger.label)").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func endpointRow(_ title: String, name: String?, connected: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(connected ? Color.green : Color.red).frame(width: 7, height: 7)
            Text(title).font(.caption).foregroundStyle(.secondary).frame(width: 46, alignment: .leading)
            Text(name ?? "—").font(.caption).lineLimit(1).truncationMode(.middle)
        }
    }

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Recent MIDI Activity").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            let recent = controller.monitor.entries.suffix(8).reversed()
            if recent.isEmpty {
                Text("No messages yet").font(.caption2).foregroundStyle(.tertiary)
            } else {
                ForEach(Array(recent), id: \.id) { entry in
                    HStack(spacing: 6) {
                        Text(entry.direction.rawValue)
                            .font(.caption2.monospaced())
                            .foregroundStyle(color(for: entry.direction))
                            .frame(width: 34, alignment: .leading)
                        Text(entry.text).font(.caption2.monospaced()).lineLimit(1).truncationMode(.tail)
                    }
                }
            }
        }
    }

    private func color(for direction: MonitorEntry.Direction) -> Color {
        switch direction {
        case .incoming: return .green
        case .outgoing: return .blue
        case .echo: return .orange
        case .ignored: return .secondary
        }
    }

    private var actions: some View {
        VStack(spacing: 6) {
            Button {
                openEditor()
            } label: {
                Label("Open EVIL PET Editor", systemImage: "macwindow").frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: DiagnosticsWindow.id)
            } label: {
                Label("MIDI Settings", systemImage: "cable.connector").frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit EVIL PET Studio", systemImage: "power").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private func openEditor() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: EvilPetStudioApp.editorWindowID)
    }
}
