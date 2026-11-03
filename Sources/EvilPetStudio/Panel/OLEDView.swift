import EvilPetCore
import SwiftUI

/// What the software OLED shows. The PET's own screen mode (input source) is not available over
/// MIDI, so this is an editor choice; click the screen to cycle it.
enum OLEDMode: String, CaseIterable {
    case editor, waveform, radio

    var next: OLEDMode { Self.allCases[(Self.allCases.firstIndex(of: self)! + 1) % Self.allCases.count] }
}

/// Software OLED in the PET's style: 128 × 64 cyan pixels on black (see `PixelScreen`).
/// - EDIT: the last-touched parameter and the encoder's Program Change target.
/// - WAVE: the buffer cannot be read over MIDI, so no waveform is drawn; the timeline shows only
///   the POSITION parameter the editor knows.
/// - FM RADIO: frequency from CC97 (76 + 32·v/127 MHz), shown only once CC97 is known.
/// With level meters on, each mode is laid out in rows 0–48 and `OLEDMeterStrip` fills the bottom
/// with real L/R input levels; meters off restores the original full-height layout.
struct OLEDView: View {
    /// 128×64 pixels at a 2.125× zoom.
    static let size = CGSize(width: 272, height: 136)

    @EnvironmentObject private var controller: StudioController
    @AppStorage("oledMode") private var modeName = OLEDMode.editor.rawValue
    @ObservedObject private var meter = AudioInputMeter.shared

    private var mode: OLEDMode { OLEDMode(rawValue: modeName) ?? .editor }
    private var rows: OLEDRows { meter.showMeters ? .withMeters : .full }

    var body: some View {
        PixelScreen(frame: frame)
            .frame(width: Self.size.width, height: Self.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(white: 0.25), lineWidth: 3))
            .contentShape(Rectangle())
            .onTapGesture { modeName = mode.next.rawValue }
            .contextMenu { AudioMeterMenu(meter: meter) }
            .onAppear { meter.attach() }
            .onDisappear { meter.detach() }
            .help(help)
    }

    private var frame: PixelFrame {
        var frame: PixelFrame
        switch mode {
        case .editor: frame = editorFrame
        case .waveform: frame = waveformFrame
        case .radio: frame = radioFrame
        }
        if meter.showMeters { OLEDMeterStrip.draw(meter.reading, into: &frame) }
        return frame
    }

    private var help: String {
        let modes = "Click to switch EDIT / WAVE / FM RADIO (editor view; the PET's input source is not available over MIDI). Right-click for the level meters."
        let screen: String
        switch mode {
        case .editor: screen = "EDIT: last touched parameter. \(modes)"
        case .waveform: screen = "WAVE: the PET's buffer cannot be read over MIDI, so no waveform is shown. The marker is the POSITION knob. \(modes)"
        case .radio: screen = "FM RADIO: CC97 → 76 + 32·v/127 MHz. Shown only once CC97 is known; \"SENT\" = set by the app, not confirmed. \(modes)"
        }
        guard meter.showMeters else { return screen }
        let source = meter.sourceLabel.map { " — \($0)" } ?? ""
        return "\(screen)\nL/R meters (\(meter.measurement.label)\(meter.vuBallistics ? ", VU" : "")): \(meter.status.label)\(source)."
    }

    // MARK: Frames

    private var editorFrame: PixelFrame {
        var frame = PixelFrame()
        if let touched = controller.lastTouched {
            let definition = ParameterRegistry.definition(touched.id)
            let value = controller.value(touched.id)
            frame.text(String(definition.name.uppercased().prefix(21)), 1, 1)
            frame.text(ValueCodec.display(value, for: definition), 1, rows.editorValue, scale: 2, bold: true)
            frame.frame(1, rows.editorBar, 126, 7)
            frame.fill(2, rows.editorBar + 1, Int(124 * ValueCodec.normalized(value)), 5)
            frame.text("CC\(definition.cc)=\(value) \(touched.origin == .hardware ? "KNOB" : "APP")", 1, rows.editorDetail)
        } else {
            frame.text("EVIL PET STUDIO", 1, 1)
            frame.text("TOUCH A KNOB", 1, rows.editorHint)
            frame.frame(1, rows.editorBar, 126, 7)
        }
        footer(&frame)
        return frame
    }

    private func footer(_ frame: inout PixelFrame) {
        var left = "PC \(controller.programIndex + 1)"
        if let sent = controller.lastSentProgram { left += " L\(sent + 1)" }
        frame.text(left, 1, rows.footer)
        if controller.shiftActive { frame.text("SHIFT", 64 - PixelFrame.textWidth("SHIFT") / 2, rows.footer) }
        let lfo = "LFO\(controller.lfoSelection.rawValue)"
        frame.text(lfo, 127 - PixelFrame.textWidth(lfo), rows.footer)
    }

    private var waveformFrame: PixelFrame {
        var frame = PixelFrame()
        // No buffer data exists over MIDI: say so instead of drawing a made-up waveform.
        for (row, line) in ["BUFFER NOT", "AVAILABLE", "OVER MIDI"].enumerated() {
            frame.text(line, 64 - PixelFrame.textWidth(line) / 2, rows.waveText + row * rows.waveLineStep)
        }
        let timeline = rows.waveTimeline
        frame.hLine(2, 125, timeline.y)
        frame.vLine(2, timeline.y - 4, timeline.bottom)
        frame.vLine(125, timeline.y - 4, timeline.bottom)
        let position = 2 + Int(123 * ValueCodec.normalized(controller.value(.position)))
        frame.vLine(position, timeline.y - 7, timeline.bottom)
        frame.text("POS", min(max(position - 8, 5), 104), timeline.y - 15)
        return frame
    }

    private var radioFrame: PixelFrame {
        var frame = PixelFrame()
        let titleScale = rows.radioTitleScale
        frame.text("FM RADIO", 64 - PixelFrame.textWidth("FM RADIO", scale: titleScale) / 2, rows.radioTitle, scale: titleScale, bold: titleScale > 1)
        let origin = controller.origin(.radioTune)
        let value = controller.value(.radioTune)
        let known = origin != .unknown
        let label = known ? "\(RadioTuning.label(value)) MHz" : "--.- MHz"
        frame.text(label, 64 - PixelFrame.textWidth(label, scale: 2) / 2, rows.radioFrequency, scale: 2, bold: true)
        // Tuning scale 76–108 MHz: a tick every 2 MHz, long ones at 80 / 90 / 100.
        let span = RadioTuning.range.upperBound - RadioTuning.range.lowerBound
        func x(_ mhz: Double) -> Int { 4 + Int(((mhz - RadioTuning.range.lowerBound) / span * 119).rounded()) }
        for mhz in stride(from: 76.0, through: 108.0, by: 2.0) {
            let long = Int(mhz) % 10 == 0
            frame.vLine(x(mhz), rows.radioTicks + (long ? 0 : 3), rows.radioTicks + 7)
        }
        if known {
            frame.triangleUp(x(RadioTuning.megahertz(value)), rows.radioTicks + 10, size: 4)
            if origin == .app { frame.text("SENT", 127 - PixelFrame.textWidth("SENT"), rows.radioSent) }
        }
        return frame
    }
}

/// Pixel rows for each screen. `full` is the original layout; `withMeters` packs the same content
/// into rows 0–48 so `OLEDMeterStrip` has the bottom of the screen.
private struct OLEDRows {
    var editorValue, editorBar, editorDetail, editorHint, footer: Int
    var waveText, waveLineStep: Int
    /// Timeline baseline row and the lowest row its end and position markers reach.
    var waveTimeline: (y: Int, bottom: Int)
    var radioTitle, radioTitleScale, radioFrequency, radioTicks, radioSent: Int

    static let full = OLEDRows(editorValue: 12, editorBar: 30, editorDetail: 41, editorHint: 16, footer: 56,
                               waveText: 8, waveLineStep: 11, waveTimeline: (56, 60),
                               radioTitle: 3, radioTitleScale: 2, radioFrequency: 22, radioTicks: 41, radioSent: 57)
    static let withMeters = OLEDRows(editorValue: 10, editorBar: 26, editorDetail: 34, editorHint: 13, footer: 42,
                                     waveText: 3, waveLineStep: 10, waveTimeline: (46, OLEDMeterStrip.contentBottom),
                                     radioTitle: 1, radioTitleScale: 1, radioFrequency: 11, radioTicks: 28, radioSent: 42)
}

/// Large encoder. Drag (or scroll-like vertical drag) to choose a Program Change number,
/// click to send it.
struct EncoderView: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.panelPalette) private var palette

    var body: some View {
        VStack(spacing: 6) {
            EndlessEncoderView(diameter: 96)
                // The knob, not the LOAD button below it, is what lines up with the OLED.
                .alignmentGuide(.oledCentre) { $0[VerticalAlignment.center] }
            Button("LOAD PC \(controller.programIndex + 1)") { controller.clickEncoder() }
                .font(.system(size: 9, weight: .heavy).width(.condensed).italic())
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().strokeBorder(palette.ink.opacity(0.6), lineWidth: 1))
                .buttonStyle(.plain)
        }
        .help("Rotate to pick a preset index, then press LOAD to send a Program Change. The device loads that file index in the folder of the last loaded preset (fw v1.56+).")
    }
}
