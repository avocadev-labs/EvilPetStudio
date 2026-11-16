import EvilPetCore
import SwiftUI

/// microSD slot under SHIFT, as printed on the PET's panel. Shows the Mac volume associated as the
/// EVIL PET card (named EVILPET / Evil Pet…, or chosen by hand); a click opens the Sample Browser.
/// The association is about this Mac only: it does not mean the PET is using the card.
struct CardSlotView: View {
    @ObservedObject private var monitor = CardMonitor.shared
    @State private var showDetails = false
    @Environment(\.panelPalette) private var palette

    var body: some View {
        let resolution = monitor.resolution
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                slot(inserted: monitor.card != nil)
                LEDView(color: ledColor(resolution), level: monitor.card == nil && !choosing(resolution) ? 0.15 : 1, size: LEDSize.card)
            }
            Text(Self.title(resolution))
                .font(.system(size: 7, weight: .heavy).italic())
                .foregroundStyle(palette.ink.opacity(monitor.card == nil ? 0.55 : 0.9))
            if let card = monitor.card {
                Text(CardSettingsView.summary(card, monitor: monitor))
                    .font(.system(size: 7, design: .monospaced))
                    .foregroundStyle(palette.ink.opacity(0.7))
                    .lineLimit(1)
            }
        }
        .frame(width: 92)
        .contentShape(Rectangle())
        .onTapGesture { showDetails = true }
        // A firmware update dropped on the slot goes straight to the card root; the popover shows the result.
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            CardFileList.loadURLs(providers) { urls in
                let firmware = urls.filter { FirmwareImage.isFirmwareName($0.lastPathComponent) }
                guard !firmware.isEmpty else { return }
                CardBrowserModel.shared.installFirmware(firmware)
                showDetails = true
            }
            return true
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { showDetails = true }
        .help(monitor.card.map { "\(CardSettingsView.summary($0, monitor: monitor)). Click to browse samples and presets. "
                + "Drop an evilpet*.fw update here to put it on the card." }
              ?? "No EVIL PET card. Name an SD card EVILPET (or Evil Pet), or click to choose a volume.")
        .popover(isPresented: $showDetails) {
            CardBrowserView(expanded: false) {
                showDetails = false
                CardBrowserWindow.open()
            }
            .frame(width: 600)
        }
    }

    private func choosing(_ resolution: CardResolution) -> Bool {
        if case .choose = resolution { return true }
        return false
    }

    static func title(_ resolution: CardResolution) -> String {
        switch resolution {
        case .associated: return "CARD CONNECTED"
        case .choose: return "CHOOSE CARD"
        case .none: return "NO CARD"
        }
    }

    private func ledColor(_ resolution: CardResolution) -> Color {
        switch resolution {
        case .associated: return Color(red: 0.25, green: 0.95, blue: 0.4)
        case .choose: return .orange
        case .none: return Color(white: 0.3)
        }
    }

    /// The panel's microSD slot as photographed: a black slot body with a thin silver lip along the
    /// top, the small square mark beside it, and the card's edge showing when one is inserted.
    private func slot(inserted: Bool) -> some View {
        HStack(alignment: .center, spacing: 4) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.04)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 60, height: 11)
                    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
                RoundedRectangle(cornerRadius: 1)
                    .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.6)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 56, height: 2.5)
                    .padding(.top, 1.5)
                RoundedRectangle(cornerRadius: 0.5)
                    .fill(inserted ? Color(white: 0.42) : .black)
                    .frame(width: 50, height: 2)
                    .padding(.top, 5)
            }
            RoundedRectangle(cornerRadius: 1)
                .fill(Color(white: 0.06))
                .frame(width: 6, height: 8)
        }
    }
}

/// Card details and association controls, shown from the slot and in the Settings tab.
struct CardSettingsView: View {
    @ObservedObject private var monitor = CardMonitor.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("EVIL PET memory card").font(.headline)
            switch monitor.resolution {
            case .associated(let card, _):
                details(card)
            case .choose(let candidates):
                Text("Several volumes are named EVILPET. Which one is the EVIL PET card?").font(.callout)
                ForEach(candidates, id: \.bsdName) { volume in
                    Button("\(volume.volumeName ?? volume.bsdName) — \(capacityText(volume)) · \(volume.bsdName)") { monitor.choose(volume) }
                }
            case .none:
                Text("NO CARD — name an SD card EVILPET (any case or spacing, e.g. Evil Pet) and it is associated automatically, or choose a volume below.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Menu("Choose volume…") {
                    ForEach(monitor.selectableVolumes, id: \.bsdName) { volume in
                        Button("\(volume.volumeName ?? volume.bsdName) (\(capacityText(volume)))") { monitor.choose(volume) }
                    }
                }
                .fixedSize()
                Button("Unassign") { monitor.unassign() }.disabled(monitor.association.uuid == nil && monitor.association.name == nil)
                Button("Automatic (EVILPET)") { monitor.resetToAutomatic() }
            }
            .controlSize(.small)
            Text("Identifies the card on this Mac only: it does not show whether the EVIL PET is using it, and there is no direct transfer to the hardware. Files reach the PET when the card is back in it and you load them there. The browser never edits presets and never formats the card.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func details(_ card: StorageDescription) -> some View {
        let capacity = monitor.capacity(of: card)
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            GridRow { Text("Status"); Text("CARD CONNECTED").bold() }
            GridRow { Text("Name"); Text(card.volumeName ?? "—") }
            GridRow { Text("Capacity"); Text(capacity.map { Self.bytes($0.total) } ?? "—") }
            GridRow { Text("Available"); Text(capacity.map { Self.bytes($0.available) } ?? "—") }
            GridRow { Text("Mounted"); Text(card.volumePath?.path ?? "not mounted") }
            GridRow { Text("Identifier"); Text(card.volumeUUID ?? "none (matched by name)").font(.caption.monospaced()) }
            GridRow { Text("Associated"); Text(monitor.association.chosenByUser ? "chosen by you" : "automatically (named \(card.volumeName ?? "EVILPET"))") }
        }
        .font(.callout)
    }

    private func capacityText(_ volume: StorageDescription) -> String {
        monitor.capacity(of: volume).map { Self.bytes($0.total) } ?? "—"
    }

    static func summary(_ card: StorageDescription, monitor: CardMonitor) -> String {
        let name = card.volumeName ?? card.bsdName
        guard let capacity = monitor.capacity(of: card) else { return name }
        return "\(name) · \(bytes(capacity.available)) free / \(bytes(capacity.total))"
    }

    static func bytes(_ count: Int64) -> String { ByteCountFormatter.string(fromByteCount: count, countStyle: .file) }
}
