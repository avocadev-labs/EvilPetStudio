import EvilPetCore
import SwiftUI

/// The meter's options as menu items: the OLED's right-click menu.
struct AudioMeterMenu: View {
    @ObservedObject var meter: AudioInputMeter

    var body: some View {
        Toggle("Show Level Meters", isOn: $meter.showMeters)
        Menu("Audio Input") { AudioInputChoices(meter: meter) }
        Picker("Measurement", selection: $meter.measurement) {
            ForEach(MeterMeasurement.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        Toggle("VU Ballistics (300 ms)", isOn: $meter.vuBallistics)
        Divider()
        Text(meter.sourceLabel.map { "\(meter.status.label): \($0)" } ?? meter.status.label)
    }
}

/// System Default plus every input device; multi-channel devices get one entry per stereo pair.
private struct AudioInputChoices: View {
    @ObservedObject var meter: AudioInputMeter

    var body: some View {
        choice("System Default", uid: AudioInputMeter.systemDefault, channel: 0)
        Divider()
        ForEach(meter.devices) { device in
            if device.inputChannels <= 2 {
                choice(device.name, uid: device.uid, channel: 0)
            } else {
                Menu(device.name) {
                    ForEach(device.channelPairs, id: \.self) { pair in
                        choice("Inputs \(AudioInputDevice.pairLabel(pair, channels: device.inputChannels))", uid: device.uid, channel: pair)
                    }
                }
            }
        }
    }

    private func choice(_ title: String, uid: String, channel: Int) -> some View {
        Toggle(title, isOn: Binding(
            get: { meter.deviceUID == uid && (uid == AudioInputMeter.systemDefault || meter.firstChannel == channel) },
            set: { if $0 { meter.select(uid: uid, firstChannel: channel) } }))
    }
}

/// Settings tab section for the OLED level meters.
struct AudioMeterSettingsView: View {
    @ObservedObject private var meter = AudioInputMeter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show L/R level meters at the bottom of the OLED", isOn: $meter.showMeters)
            Picker("Input device", selection: deviceBinding) {
                Text("System Default").tag(AudioInputMeter.systemDefault)
                ForEach(meter.devices) { Text($0.name).tag($0.uid) }
            }
            .frame(maxWidth: 420)
            if let device = meter.resolvedDevice, device.inputChannels > 2 {
                Picker("Inputs", selection: $meter.firstChannel) {
                    ForEach(device.channelPairs, id: \.self) { Text(AudioInputDevice.pairLabel($0, channels: device.inputChannels)).tag($0) }
                }
                .frame(maxWidth: 220)
            }
            Picker("Measurement", selection: $meter.measurement) {
                ForEach(MeterMeasurement.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
            Toggle("VU ballistics (300 ms integration instead of instant peak, 20 dB / 1.5 s fall)", isOn: $meter.vuBallistics)
            Text(meter.sourceLabel.map { "\(meter.status.label): \($0)" } ?? meter.status.label)
                .font(.caption).foregroundStyle(meter.status == .running ? Color.secondary : Color.orange)
            Text("Meters show real audio arriving at this input (not MIDI). Peak hold 1.5 s; the L/R label inverts for 2 s after a sample reaches 0 dBFS. Audio is measured, never recorded.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var deviceBinding: Binding<String> {
        Binding(get: { meter.deviceUID }, set: { meter.select(uid: $0, firstChannel: 0) })
    }
}
