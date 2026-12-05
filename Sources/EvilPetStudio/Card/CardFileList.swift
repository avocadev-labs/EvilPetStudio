import EvilPetCore
import SwiftUI
import UniformTypeIdentifiers

/// The card listing on OLED glass: path bar, search, sort, and one row per entry. The selected
/// row is inverted, like the PET's menus; folders carry the PET's ≡ mark. WAVs dropped from Finder
/// copy into the current folder, or into a folder row they are dropped on.
struct CardFileList: View {
    @ObservedObject var model: CardBrowserModel
    @ObservedObject private var audition = SampleAudition.shared
    @State private var dropTargeted = false
    @Environment(\.cardNamePrompt) private var namePrompt

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Rectangle().fill(CardStyle.cyan.opacity(0.25)).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if model.folder.isEmpty == false && model.query.isEmpty {
                            row(label: "..", glyph: "arrow.turn.left.up", detail: "UP", selected: false)
                                .onTapGesture { model.goUp() }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { model.goUp() }
                        }
                        ForEach(model.visibleEntries) { entry in
                            entryRow(entry).id(entry.path)
                        }
                        if model.visibleEntries.isEmpty {
                            Text(model.query.isEmpty ? (model.scanning ? "READING CARD…" : "EMPTY — DROP WAV FILES HERE") : "NO MATCH")
                                .font(CardStyle.screen(10, weight: .bold))
                                .foregroundStyle(CardStyle.cyan.opacity(0.6))
                                .padding(.top, 24)
                        }
                    }
                }
                .onChange(of: model.selection) { _, path in if let path { proxy.scrollTo(path) } }
            }
        }
        .background(CardStyle.oled)
        .overlay(RoundedRectangle(cornerRadius: 2).stroke(CardStyle.cyan, lineWidth: dropTargeted ? 2 : 0))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            Self.loadURLs(providers) { model.importFiles($0) }
            return true
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 6) {
            Button { model.goUp() } label: { Image(systemName: "chevron.left") }
                .disabled(model.folder.isEmpty)
                .help("Up one folder")
            Text("/" + model.folder)
                .font(CardStyle.screen(10, weight: .bold))
                .foregroundStyle(CardStyle.cyan)
                .lineLimit(1).truncationMode(.head)
            Spacer(minLength: 4)
            HStack(spacing: 3) {
                Image(systemName: "magnifyingglass").font(.system(size: 9))
                TextField("SEARCH CARD", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(CardStyle.screen(10))
                    .frame(width: 96)
            }
            .foregroundStyle(CardStyle.cyan)
            .padding(.horizontal, 5)
            .frame(height: 18)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(CardStyle.cyan.opacity(0.5), lineWidth: 1))
            Menu {
                Picker("Sort by", selection: $model.sort) {
                    ForEach(CardSort.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                Toggle("Ascending", isOn: $model.ascending)
            } label: {
                Text(model.sort.title.uppercased() + (model.ascending ? " ↑" : " ↓"))
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Sort (folders stay first)")
            Button { namePrompt(NamePrompt(purpose: .newFolder)) } label: { Image(systemName: "folder.badge.plus") }
                .help("New folder here")
            Button("48K") { model.convertOnImport.toggle() }
                .buttonStyle(OLEDButtonStyle(on: model.convertOnImport))
                .help(model.convertOnImport
                      ? "Convert on import: ON — dropped WAVs that are not 48 kHz 24-bit mono are written converted. Originals on the Mac are unchanged."
                      : "Convert on import: OFF — dropped WAVs are copied unchanged (formats the PET cannot load are refused).")
        }
        .buttonStyle(OLEDButtonStyle())
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }

    // MARK: Rows

    private func entryRow(_ entry: CardEntry) -> some View {
        let selected = model.selection == entry.path
        return row(label: model.query.isEmpty ? entry.name : entry.path, glyph: glyph(entry), detail: detail(entry),
                   selected: selected, badge: badge(entry), playing: audition.playing == model.url(entry.path))
            .onTapGesture(count: 2) { model.open(entry) }
            // Selects at once; a plain second onTapGesture would wait for the double-click timeout.
            .simultaneousGesture(TapGesture().onEnded { model.selection = entry.path })
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.selection = entry.path }
            .accessibilityAction(named: entry.kind == .folder ? "Open" : "Play") { model.open(entry) }
            .accessibilityAction(named: "Rename") { namePrompt(NamePrompt(purpose: .rename(entry))) }
            .contextMenu { menu(entry) }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                // Onto a folder row: into that folder; onto a file row: into the folder being shown.
                Self.loadURLs(providers) { model.importFiles($0, into: entry.kind == .folder ? entry.path : nil) }
                return true
            }
            .help(help(entry))
    }

    private func row(label: String, glyph: String, detail: String, selected: Bool, badge: (String, Color)? = nil, playing: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: playing ? "speaker.wave.2.fill" : glyph)
                .font(.system(size: 9, weight: .bold))
                .frame(width: 14)
            Text(label).font(CardStyle.screen(11, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            if let badge {
                Text(badge.0)
                    .font(CardStyle.screen(8, weight: .heavy))
                    .padding(.horizontal, 3)
                    .foregroundStyle(selected ? CardStyle.oled : badge.1)
                    .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(selected ? CardStyle.oled : badge.1, lineWidth: 1))
            }
            Text(detail).font(CardStyle.screen(10)).lineLimit(1).fixedSize()
        }
        .foregroundStyle(selected ? CardStyle.oled : CardStyle.cyan)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(selected ? CardStyle.cyan : .clear)
        .contentShape(Rectangle())
    }

    private func glyph(_ entry: CardEntry) -> String {
        switch entry.kind {
        case .folder: return "line.3.horizontal"   // the PET marks folders with ≡
        case .preset: return "dial.low"
        case .wav: return "waveform"
        case .presetBackup: return "clock.arrow.circlepath"
        case .other: return "doc"
        }
    }

    private func detail(_ entry: CardEntry) -> String {
        switch entry.kind {
        case .folder: return "\(model.index.children(of: entry.path).count) ITEMS"
        case .wav:
            guard let wav = entry.wav else { return CardSettingsView.bytes(entry.size) }
            return "\(Self.khz(wav.sampleRate)) \(wav.bitsPerSample)B \(wav.channels == 1 ? "M" : wav.channels == 2 ? "ST" : "\(wav.channels)CH") \(Self.time(wav.duration))"
        case .preset:
            switch model.index.reference(of: entry) {
            case .resolved(let wav): return "→ " + wav.name
            case .missing: return "NO WAV"
            case .none: return "LIVE"
            }
        case .presetBackup, .other: return CardSettingsView.bytes(entry.size)
        }
    }

    private func badge(_ entry: CardEntry) -> (String, Color)? {
        if entry.readError != nil { return ("ERR", CardStyle.red) }
        if let compatibility = entry.compatibility {
            switch compatibility.level {
            case .native: return ("OK", CardStyle.cyan)
            case .loads: return ("LOADS", CardStyle.amber)
            case .unsupported: return ("NO", CardStyle.red)
            }
        }
        if entry.kind == .preset { return ("RO", CardStyle.cyan.opacity(0.7)) }
        return nil
    }

    private func help(_ entry: CardEntry) -> String {
        if let error = entry.readError { return error }
        if let compatibility = entry.compatibility {
            return compatibility.notes.isEmpty ? "48 kHz 24-bit mono — the PET's native format" : compatibility.notes.joined(separator: "\n")
        }
        if entry.kind == .preset { return "Preset, shown read-only. Load it on the PET with LOAD PRESET." }
        if entry.kind == .folder { return "Double-click to open" }
        return entry.name
    }

    @ViewBuilder
    private func menu(_ entry: CardEntry) -> some View {
        if entry.kind == .folder {
            Button("Open") { model.open(entry) }
        }
        if entry.kind == .wav, let url = model.url(entry.path) {
            Button(audition.playing == url ? "Stop" : "Play on Mac") { SampleAudition.shared.toggle(url) }
        }
        if case .resolved(let wav) = model.index.reference(of: entry), let url = model.url(wav.path) {
            Button(audition.playing == url ? "Stop" : "Play \(wav.name) on Mac") { SampleAudition.shared.toggle(url) }
            Button("Select \(wav.name)") { model.selection = wav.path }
        }
        Divider()
        Button("Rename…") { namePrompt(NamePrompt(purpose: .rename(entry))) }
        Menu("Move to") {
            Button("Card root") { model.move(entry, to: "") }.disabled(entry.folder.isEmpty)
            ForEach(model.folders) { folder in
                Button(folder.path) { model.move(entry, to: folder.path) }
                    .disabled(CardNaming.same(folder.path, entry.folder) || CardNaming.same(folder.path, entry.path))
            }
        }
        if entry.compatibility?.benefitsFromConversion == true {
            Button("Make 48 kHz 24-bit Mono Copy") { model.convert(entry) }
        }
        Divider()
        Button("Show in Finder") {
            model.selection = entry.path
            model.revealInFinder()
        }
    }

    // MARK: Helpers

    static func khz(_ rate: Int) -> String {
        rate % 1000 == 0 ? "\(rate / 1000)K" : String(format: "%.1fK", Double(rate) / 1000)
    }

    static func time(_ seconds: Double) -> String {
        seconds < 60 ? String(format: "%.1fS", seconds) : String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }

    /// Resolves dropped Finder items to file URLs, then hands them over on the main thread.
    static func loadURLs(_ providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url, url.isFileURL { lock.lock(); urls.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(urls.sorted { $0.lastPathComponent < $1.lastPathComponent }) }
    }
}
