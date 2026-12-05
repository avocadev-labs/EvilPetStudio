import EvilPetCore
import SwiftUI

/// Details of the selected card entry on OLED glass. WAVs: waveform, format, EVIL PET check,
/// presets that load it, audition. Presets: the referenced WAV and the stored settings, read-only.
struct CardInspectorView: View {
    @ObservedObject var model: CardBrowserModel
    var screenWidth: CGFloat
    @ObservedObject private var audition = SampleAudition.shared

    var body: some View {
        Group {
            if let entry = model.selectedEntry {
                switch entry.kind {
                case .wav: wav(entry)
                case .preset: preset(entry)
                case .folder: summary(entry, lines: ["FOLDER", "\(model.index.children(of: entry.path).count) items", "Double-click to open"])
                case .presetBackup: summary(entry, lines: ["PRESET BACKUP", "Written by the PET when a preset is overwritten."])
                case .other: summary(entry, lines: ["NOT USED BY THE PET", CardSettingsView.bytes(entry.size)])
                }
            } else {
                summary(nil, lines: [counts, "Select a file. Drop WAVs from Finder to copy them to the card."])
            }
        }
        .foregroundStyle(CardStyle.cyan)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: shownWAV.map(model.peakKey)) { if let wav = shownWAV { model.loadWaveform(for: wav) } }
    }

    private var counts: String {
        let entries = model.index.entries
        return "\(entries.filter { $0.kind == .preset }.count) PRESETS · \(entries.filter { $0.kind == .wav }.count) WAVS · \(entries.filter { $0.kind == .folder }.count) FOLDERS"
    }

    // MARK: WAV

    private func wav(_ entry: CardEntry) -> some View {
        let url = model.url(entry.path)
        let playing = url != nil && audition.playing == url
        return layout(screen: waveformScreen(entry, playing: playing)) {
            title(entry.name)
            if let info = entry.wav, let compatibility = entry.compatibility {
                line("\(CardFileList.khz(info.sampleRate))HZ · \(info.bitsPerSample)-BIT · \(info.channels == 1 ? "MONO" : info.channels == 2 ? "STEREO" : "\(info.channels) CH") · \(CardFileList.time(info.duration)) · \(CardSettingsView.bytes(entry.size))")
                verdict(compatibility)
            } else if let error = entry.readError {
                line(error, color: CardStyle.red)
            }
            ForEach(EvilPetCompatibility.nameIssues(entry.name), id: \.self) { line($0, color: CardStyle.amber) }
            let users = model.index.presets(using: entry)
            if !users.isEmpty {
                line("LOADED BY " + users.map(\.name).joined(separator: ", "), color: CardStyle.cyan.opacity(0.8))
            }
            HStack(spacing: 6) {
                if let url {
                    Button(playing ? "■ STOP" : "▶ PLAY") { audition.toggle(url) }
                        .help("Audition through this Mac's output (not the PET)")
                }
                if entry.compatibility?.benefitsFromConversion == true {
                    Button("48K COPY") { model.convert(entry) }
                        .help("Write \(CardNaming.convertedName(for: entry.name)) next to it: 48 kHz, 24-bit, mono. The original stays unchanged.")
                }
            }
            .buttonStyle(OLEDButtonStyle())
            if let error = audition.error { line(error, color: CardStyle.red) }
        }
    }

    private func waveformScreen(_ entry: CardEntry, playing: Bool) -> PixelFrame {
        WaveformScreen.frame(peaks: model.waveform(for: entry), progress: playing ? audition.progress : nil)
    }

    /// The WAV whose waveform is on screen: the selection, or the selected preset's sample.
    private var shownWAV: CardEntry? {
        guard let entry = model.selectedEntry else { return nil }
        if entry.kind == .wav { return entry }
        if case .resolved(let wav) = model.index.reference(of: entry) { return wav }
        return nil
    }

    private func verdict(_ compatibility: WAVCompatibility) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            switch compatibility.level {
            case .native: line("● NATIVE — 48 kHz 24-bit mono, loads without conversion", color: CardStyle.cyan)
            case .loads: line("● LOADS ON THE PET", color: CardStyle.amber)
            case .unsupported: line("● THE PET CANNOT LOAD THIS FILE", color: CardStyle.red)
            }
            ForEach(compatibility.notes, id: \.self) { line("  " + $0, color: CardStyle.color(compatibility.level).opacity(0.85)) }
        }
    }

    // MARK: Preset

    private func preset(_ entry: CardEntry) -> some View {
        let reference = model.index.reference(of: entry)
        var screen = PixelFrame()
        var referenced: CardEntry?
        switch reference {
        case .resolved(let wav):
            referenced = wav
            screen = waveformScreen(wav, playing: model.url(wav.path).map { audition.playing == $0 } ?? false)
        case .missing, .none:
            screen = CardBrowserView.message(entry.preset?.source.map { $0.uppercased() + " IN" } ?? "NO WAV")
        }
        return layout(screen: screen) {
            HStack(spacing: 6) {
                title(entry.name)
                Text("READ ONLY").font(CardStyle.screen(8, weight: .heavy)).padding(.horizontal, 3)
                    .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(CardStyle.cyan, lineWidth: 1))
            }
            if let error = entry.readError {
                line(error, color: CardStyle.red)
            } else if let preset = entry.preset {
                switch reference {
                case .resolved(let wav): line("WAV → \(wav.name)")
                case .missing(let name): line("WAV “\(name)” is not in this folder — loads without a sample (normal for live-input presets)", color: CardStyle.amber)
                case .none: line("No WAV — live input preset")
                }
                if let referenced, let url = model.url(referenced.path) {
                    Button(audition.playing == url ? "■ STOP" : "▶ PLAY WAV") { audition.toggle(url) }
                        .buttonStyle(OLEDButtonStyle())
                        .help("Audition the preset's sample through this Mac. Knob settings are not applied.")
                }
                modes(preset)
                ParameterStrip(params: preset.params).frame(height: 34)
                line("LFO 1/2/3 → \(preset.lfoAssignments.map(String.init).joined(separator: " / ")) params"
                     + (preset.selectedLFO.map { " · SELECTED LFO \($0 + 1)" } ?? "")
                     + (preset.pedalPoints > 0 ? " · PEDAL \(preset.pedalPoints) PTS" : ""), color: CardStyle.cyan.opacity(0.8))
            }
        }
    }

    private func modes(_ preset: EVLPreset) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 1) {
            ForEach(Array(stride(from: 0, to: preset.modes.count, by: 2)), id: \.self) { row in
                GridRow {
                    ForEach(preset.modes[row..<min(row + 2, preset.modes.count)], id: \.key) { field in
                        Text(field.key.replacingOccurrences(of: "_", with: " ").uppercased()).font(CardStyle.screen(8)).opacity(0.6)
                        Text(field.value.uppercased()).font(CardStyle.screen(9, weight: .bold))
                    }
                }
            }
        }
    }

    // MARK: Layout

    private func summary(_ entry: CardEntry?, lines: [String]) -> some View {
        layout(screen: CardBrowserView.message(entry == nil ? "CARD" : entry!.kind == .folder ? "FOLDER" : "FILE")) {
            if let entry { title(entry.name) }
            ForEach(lines, id: \.self) { line($0) }
        }
    }

    /// Compact: screen left, text right. Expanded (wider than 260): screen above the text.
    @ViewBuilder
    private func layout<Content: View>(screen: PixelFrame, @ViewBuilder content: () -> Content) -> some View {
        if screenWidth > 260 {
            VStack(alignment: .leading, spacing: 10) {
                CardOLEDScreen(frame: screen, width: screenWidth)
                VStack(alignment: .leading, spacing: 5) { content() }
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                CardOLEDScreen(frame: screen, width: screenWidth)
                VStack(alignment: .leading, spacing: 4) { content() }
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(CardStyle.screen(12, weight: .bold)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
    }

    private func line(_ text: String, color: Color = CardStyle.cyan) -> some View {
        Text(text).font(CardStyle.screen(9)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }
}

/// The preset's 27 knob values (0…1) as thin cyan bars; hover a bar for its name.
private struct ParameterStrip: View {
    let params: [EVLPreset.Field<Double>]

    var body: some View {
        GeometryReader { geometry in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(params, id: \.key) { param in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Rectangle().fill(CardStyle.cyan)
                            .frame(height: max(1, geometry.size.height * min(max(param.value, 0), 1)))
                    }
                    .background(CardStyle.cyan.opacity(0.1))
                    .help("\(param.key.replacingOccurrences(of: "_", with: " ")): \(Int((param.value * 100).rounded())) %")
                }
            }
        }
    }
}
