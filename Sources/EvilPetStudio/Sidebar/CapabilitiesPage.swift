import EvilPetCore
import SwiftUI

/// The capability matrix: what the Mac can reach directly, indirectly, or not at all.
struct CapabilitiesPage: View {
    @State private var filter: CapabilityStatus?
    @Environment(\.compactChrome) private var compact

    private var rows: [Capability] {
        filter.map(CapabilityMatrix.rows) ?? CapabilityMatrix.all
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            HStack {
                Picker("Show", selection: $filter) {
                    Text("All (\(CapabilityMatrix.all.count))").tag(CapabilityStatus?.none)
                    ForEach(CapabilityStatus.allCases, id: \.self) { status in
                        Text("\(status.rawValue) (\(CapabilityMatrix.rows(status).count))").tag(CapabilityStatus?.some(status))
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(compact ? .small : .regular)
                .frame(maxWidth: 620)
                Spacer()
            }
            Text("Direct MIDI = a documented or firmware-verified message. Software-side = the app produces the effect itself. Hardware only = the device's menus or keys; no MIDI or SysEx protocol exists for it.")
                .font(.caption).foregroundStyle(.secondary)
            if compact { compactList } else { table }
        }
        .padding(compact ? 10 : 16)
    }

    private var table: some View {
        Table(rows) {
            TableColumn("Area", value: \.area).width(min: 80, ideal: 100, max: 120)
            TableColumn("Feature", value: \.feature).width(min: 180, ideal: 240)
            TableColumn("Status") { row in
                Text(row.status.rawValue).font(.caption.bold()).foregroundStyle(color(row.status))
            }
            .width(min: 90, ideal: 110, max: 130)
            TableColumn("How / why", value: \.detail)
        }
    }

    /// The popover's fixed width truncates a four-column table, so each row is two lines there
    /// and the explanation wraps instead.
    private var compactList: some View {
        List(rows) { row in
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(row.area).font(.caption).foregroundStyle(.secondary).frame(width: 74, alignment: .leading)
                    Text(row.feature).font(.callout.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(row.status.rawValue).font(.caption2.bold()).foregroundStyle(color(row.status))
                }
                Text(row.detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 80)
            }
            .padding(.vertical, 1)
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }

    private func color(_ status: CapabilityStatus) -> Color {
        switch status {
        case .midi: return .green
        case .software: return .blue
        case .hardware: return .orange
        }
    }
}
