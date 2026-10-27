import EvilPetCore
import SwiftUI

/// Software OLED: shows the last-touched parameter and the encoder's Program Change target.
/// It does not show the device's waveform: that buffer is not available over MIDI.
struct OLEDView: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let touched = controller.lastTouched {
                let definition = ParameterRegistry.definition(touched.id)
                let value = controller.value(touched.id)
                HStack {
                    Text(definition.name.uppercased())
                    Spacer()
                    Text(ValueCodec.display(value, for: definition))
                }
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                ValueBar(level: ValueCodec.normalized(value))
                Text("CC\(definition.cc) = \(value)  ·  \(touched.origin == .hardware ? "FROM KNOB" : "FROM APP")")
                    .font(.system(size: 10, design: .monospaced))
            } else {
                Text("EVIL PET STUDIO").font(.system(size: 14, weight: .bold, design: .monospaced))
                ValueBar(level: 0)
                Text("touch a knob").font(.system(size: 10, design: .monospaced))
            }
            Spacer(minLength: 0)
            HStack {
                Text("PC \(controller.programIndex + 1)")
                if let sent = controller.lastSentProgram { Text("· loaded \(sent + 1)").opacity(0.6) }
                Spacer()
                Text(controller.shiftActive ? "SHIFT" : "")
                Text("LFO\(controller.lfoSelection.rawValue)")
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(Theme.oledText)
        .padding(10)
        .frame(width: 250, height: 112)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(white: 0.25), lineWidth: 3))
    }
}

private struct ValueBar: View {
    let level: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle().stroke(Theme.oledText.opacity(0.6), lineWidth: 1)
                Rectangle().fill(Theme.oledText).frame(width: max(1, geometry.size.width * level))
            }
        }
        .frame(height: 9)
    }
}

/// Large encoder. Drag (or scroll-like vertical drag) to choose a Program Change number,
/// click to send it.
struct EncoderView: View {
    @EnvironmentObject private var controller: StudioController
    @State private var dragStart: Int?

    var body: some View {
        VStack(spacing: 4) {
            KnobView(value: UInt8(controller.programIndex), diameter: 72, accent: .clear,
                     onChange: { controller.turnEncoder(by: Int($0) - controller.programIndex) },
                     onReset: {})
                .simultaneousGesture(TapGesture().onEnded { controller.clickEncoder() })
            Text("drag: preset · click: load").font(.system(size: 9)).foregroundStyle(Theme.ink.opacity(0.7))
        }
        .help("Rotate to pick a preset index, click to send Program Change. The device loads that file index in the folder of the last loaded preset (fw v1.56+).")
    }
}
