import EvilPetCore
import SwiftUI

/// Live MIDI monitor with direction filters.
struct MonitorPage: View {
    @EnvironmentObject private var controller: StudioController
    @State private var hidden: Set<MonitorEntry.Direction> = []
    @Environment(\.compactChrome) private var compact

    private static let timeFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ForEach([MonitorEntry.Direction.outgoing, .incoming, .echo, .ignored], id: \.self) { direction in
                    Toggle(direction.rawValue, isOn: Binding(
                        get: { !hidden.contains(direction) },
                        set: { if $0 { hidden.remove(direction) } else { hidden.insert(direction) } }))
                        .toggleStyle(.button)
                }
                Spacer()
                Toggle("Pause", isOn: $controller.monitorPaused).toggleStyle(.button)
                Button("Clear") { controller.clearMonitor() }
            }
            ScrollViewReader { proxy in
                List(controller.monitor.entries.filter { !hidden.contains($0.direction) }) { entry in
                    HStack(spacing: 10) {
                        Text(Self.timeFormat.string(from: entry.time)).foregroundStyle(.secondary)
                        Text(entry.direction.rawValue).bold().foregroundStyle(color(entry.direction)).frame(width: 40, alignment: .leading)
                        Text(entry.text)
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .id(entry.id)
                }
                .onChange(of: controller.monitor.entries.last?.id) { _, last in
                    if let last { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            Text("ECHO = the device's MIDI THRU returning a CC the app sent; it is dropped and never re-sent (feedback-loop guard).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .controlSize(compact ? .small : .regular)
        .padding(compact ? 10 : 16)
    }

    private func color(_ direction: MonitorEntry.Direction) -> Color {
        switch direction {
        case .outgoing: return Theme.ledBlue
        case .incoming: return .green
        case .echo: return .purple
        case .ignored: return .secondary
        }
    }
}
