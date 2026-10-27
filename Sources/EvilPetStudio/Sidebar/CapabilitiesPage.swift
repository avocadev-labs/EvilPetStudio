import EvilPetCore
import SwiftUI

/// The capability matrix: what the Mac can reach directly, indirectly, or not at all.
struct CapabilitiesPage: View {
    @State private var filter: CapabilityStatus?

    private var rows: [Capability] {
        filter.map(CapabilityMatrix.rows) ?? CapabilityMatrix.all
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("Show", selection: $filter) {
                    Text("All (\(CapabilityMatrix.all.count))").tag(CapabilityStatus?.none)
                    ForEach(CapabilityStatus.allCases, id: \.self) { status in
                        Text("\(status.rawValue) (\(CapabilityMatrix.rows(status).count))").tag(CapabilityStatus?.some(status))
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 620)
                Spacer()
            }
            Text("Direct MIDI = a documented or firmware-verified message. Software-side = the app produces the effect itself. Hardware only = the device's menus or keys; no MIDI or SysEx protocol exists for it.")
                .font(.caption).foregroundStyle(.secondary)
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
        .padding(16)
    }

    private func color(_ status: CapabilityStatus) -> Color {
        switch status {
        case .midi: return .green
        case .software: return .blue
        case .hardware: return .orange
        }
    }
}
