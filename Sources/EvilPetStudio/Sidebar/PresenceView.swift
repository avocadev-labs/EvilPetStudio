import EvilPetCore
import SwiftUI

/// Adapter / EVIL PET presence with the time of the last MIDI received from the PET.
struct PresenceView: View {
    @EnvironmentObject private var controller: StudioController
    var compact = false

    var body: some View {
        let presence = controller.presence
        HStack(spacing: 6) {
            Circle().fill(Self.color(presence.state)).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(presence.title).font(.caption.bold())
                Text(detail(presence)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .help(Self.explanation)
    }

    static func color(_ state: ConnectionPresence.State) -> Color {
        switch state {
        case .disconnected: return .red
        case .notVerified: return .orange
        case .active: return .green
        }
    }

    private func detail(_ presence: ConnectionPresence) -> String {
        let adapter = presence.adapterConnected ? "USB adapter connected" : "USB adapter not found"
        guard let heard = presence.lastHeard else { return compact ? adapter : "\(adapter) · nothing received yet" }
        let time = heard.formatted(date: .omitted, time: .standard)
        return "\(adapter) · last MIDI \(time)\(controller.lastHeardWasEcho ? " (THRU echo)" : "")"
    }

    static let explanation = """
        USB adapter: CoreMIDI reports the adapter's ports online.
        EVIL PET Active: MIDI arrived from the PET in the last 30 s (its knobs / keys, preset loads, or the THRU echo of an app send — which only returns while the PET is powered).
        Not Verified: the adapter is there but the PET has been silent. An idle PET sends nothing, so this does not mean it is off.
        The PET has no Active Sensing, clock output or identity reply, so the editor never polls it.
        """
}
