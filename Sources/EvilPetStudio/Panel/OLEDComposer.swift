import EvilPetCore
import Foundation

/// Draws the software OLED's frame for a mode: used by `OLEDView` on the panel and by EVIL PET
/// Link, so the plug-in shows exactly the same pixels.
@MainActor
struct OLEDComposer {
    let controller: StudioController
    let mode: OLEDMode
    let meter: AudioInputMeter

    private var rows: OLEDRows { meter.showMeters ? .withMeters : .full }

    var frame: PixelFrame {
        var frame: PixelFrame
        switch mode {
        case .editor: frame = editorFrame
        case .waveform: frame = waveformFrame
        case .radio: frame = radioFrame
        }
        if meter.showMeters { OLEDMeterStrip.draw(meter.reading, into: &frame) }
        return frame
    }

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
