import EvilPetCore
import SwiftUI
import UniformTypeIdentifiers

/// The EVIL PET card's Sample Browser: compact in the card-slot popover, expanded in its own window.
/// Lists folders, presets and WAVs; drops from Finder copy onto the card (never replacing a file);
/// presets are shown read-only.
struct CardBrowserView: View {
    var expanded: Bool
    /// Opens the expanded window (compact mode only).
    var onExpand: (() -> Void)?

    @ObservedObject private var model = CardBrowserModel.shared
    @ObservedObject private var monitor = CardMonitor.shared
    @State private var prompt: NamePrompt?
    @State private var showAssociation = false
    @State private var showSync = false
    @ObservedObject private var sync = CardSyncModel.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.root == nil {
                noCard
            } else if expanded {
                HStack(spacing: 0) {
                    CardFileList(model: model).frame(minWidth: 420)
                    Rectangle().fill(CardStyle.pinkEdge).frame(width: 6)
                    ScrollView { CardInspectorView(model: model, screenWidth: 300).padding(12) }
                        .frame(width: 340)
                        .background(CardStyle.oled)
                }
            } else {
                CardFileList(model: model).frame(height: 230)
                Rectangle().fill(CardStyle.pinkEdge).frame(height: 4)
                CardInspectorView(model: model, screenWidth: 192).padding(10).frame(height: 214, alignment: .top)
                    .background(CardStyle.oled)
            }
            statusLine
        }
        .background(CardStyle.pink)
        .environment(\.panelPalette, .connected)
        .environment(\.colorScheme, .dark)
        .sheet(item: $prompt) { prompt in NamePromptSheet(prompt: prompt, model: model) }
        .alert(model.confirmation?.title ?? "", isPresented: Binding(get: { model.confirmation != nil }, set: { if !$0 { model.confirmation = nil } }),
               presenting: model.confirmation) { confirmation in
            Button("Cancel", role: .cancel) {}
            Button(confirmation.action, role: .destructive) { confirmation.perform() }
        } message: { Text($0.message) }
        .environment(\.cardNamePrompt) { prompt = $0 }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                LEDView(color: model.root == nil ? Color(white: 0.3) : Color(red: 0.25, green: 0.95, blue: 0.4),
                        level: model.root == nil ? 0.15 : 1, size: LEDSize.card)
                Text("SD CARD").font(CardStyle.legend(12))
                Text(monitor.card?.volumeName ?? "NO CARD").font(CardStyle.legend(12)).opacity(0.6).lineLimit(1)
                Spacer(minLength: 4)
                if model.root != nil {
                    Button { model.revealInFinder() } label: { Label("FINDER", systemImage: "folder") }
                        .help("Show the selected item (or this folder) in Finder")
                    Button { showSync = true } label: { Label("SYNC", systemImage: "arrow.triangle.2.circlepath") }
                        .help("CLOUDY.WAV: preview and sync this card with the Mac's mirror folder")
                        .sheet(isPresented: $showSync) { CardSyncView() }
                    Button { model.eject() } label: { Label("EJECT", systemImage: "eject") }
                        .help("Unmount and eject the card so it can be removed safely")
                        .disabled(model.busy != nil || sync.isBusy)
                }
                if let onExpand {
                    Button { onExpand() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                        .help("Open the larger Sample Browser window")
                }
                Button { showAssociation.toggle() } label: { Image(systemName: "gearshape") }
                    .help("Which volume is the EVIL PET card")
                    .popover(isPresented: $showAssociation) { CardSettingsView().padding(16).frame(width: 380) }
            }
            .buttonStyle(PetKeyButtonStyle())
            .foregroundStyle(CardStyle.ink)
            if let card = monitor.card, let capacity = monitor.capacity(of: card) {
                CapacityBar(total: capacity.total, available: capacity.available)
            }
            if model.sidecarCount > 0 {
                HStack(spacing: 6) {
                    Text("\(model.sidecarCount) macOS “._” FILES ON THE CARD — the PET may list them as WAVs")
                        .font(CardStyle.legend(9)).foregroundStyle(CardStyle.ink)
                    Spacer(minLength: 4)
                    Button("CLEAN") { model.cleanSidecars() }.buttonStyle(PetKeyButtonStyle())
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var noCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardOLEDScreen(frame: Self.message("NO CARD"), width: 192)
            CardSettingsView()
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: expanded ? .infinity : nil, alignment: .topLeading)
        .foregroundStyle(CardStyle.ink)
    }

    private var statusLine: some View {
        HStack(spacing: 6) {
            if model.busy != nil || model.scanning { ProgressView().controlSize(.mini) }
            Text(model.busy ?? model.status?.text ?? "Files copied here are on the card only; choose them on the PET to load them.")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(statusColor)
                .lineLimit(expanded ? 2 : 3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var statusColor: Color {
        switch model.status?.tone {
        case .failure: return Color(hex: 0x9E1120)
        case .warning: return Color(hex: 0x7A4A00)
        default: return CardStyle.ink.opacity(0.85)
        }
    }

    static func message(_ text: String) -> PixelFrame {
        var frame = PixelFrame()
        frame.text(text, (PixelFrame.width - PixelFrame.textWidth(text, scale: 2)) / 2, 25, scale: 2, bold: true)
        return frame
    }
}

/// Used / free space, drawn like a VU strip on OLED glass.
private struct CapacityBar: View {
    let total: Int64
    let available: Int64

    var body: some View {
        let used = total > 0 ? Double(total - available) / Double(total) : 0
        HStack(spacing: 8) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(CardStyle.oled)
                    HStack(spacing: 1) {
                        let segments = max(Int(geometry.size.width / 4), 1)
                        ForEach(0..<segments, id: \.self) { segment in
                            Rectangle().fill(CardStyle.cyan.opacity(Double(segment) / Double(segments) < used ? 1 : 0.12))
                        }
                    }
                    .padding(2)
                }
            }
            .frame(height: 10)
            Text("\(CardSettingsView.bytes(available)) FREE / \(CardSettingsView.bytes(total))")
                .font(CardStyle.legend(9))
                .foregroundStyle(CardStyle.ink)
                .fixedSize()
        }
    }
}

// MARK: - Name prompt

/// Asks for a name: rename an entry or create a folder.
struct NamePrompt: Identifiable {
    enum Purpose { case rename(CardEntry), newFolder }
    let id = UUID()
    var purpose: Purpose

    var initial: String {
        if case .rename(let entry) = purpose { return entry.name }
        return "NEW FOLDER"
    }
}

private struct NamePromptKey: EnvironmentKey { static let defaultValue: (NamePrompt) -> Void = { _ in } }

extension EnvironmentValues {
    /// Opens the browser's name sheet.
    var cardNamePrompt: (NamePrompt) -> Void {
        get { self[NamePromptKey.self] }
        set { self[NamePromptKey.self] = newValue }
    }
}

private struct NamePromptSheet: View {
    let prompt: NamePrompt
    let model: CardBrowserModel
    @State private var name = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            TextField("Name", text: $name).textFieldStyle(.roundedBorder).frame(width: 300).onSubmit(commit)
            ForEach(EvilPetCompatibility.nameIssues(name), id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
            if CardNaming.sanitize(name) != name.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                Text("Will be saved as “\(CardNaming.sanitize(name))”").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(action: commit) { Text(isRename ? "Rename" : "Create") }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16)
        .onAppear { name = prompt.initial }
    }

    private var isRename: Bool {
        if case .rename = prompt.purpose { return true }
        return false
    }

    private var title: String {
        if case .rename(let entry) = prompt.purpose { return "Rename “\(entry.name)”" }
        return "New folder on the card"
    }

    private func commit() {
        let purpose = prompt.purpose, name = name
        dismiss()
        // After the sheet is gone, so a confirmation alert can be presented.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            switch purpose {
            case .rename(let entry): model.rename(entry, to: name)
            case .newFolder: model.makeFolder(named: name)
            }
        }
    }
}
