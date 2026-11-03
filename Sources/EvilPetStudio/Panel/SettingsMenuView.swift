import EvilPetCore
import SwiftUI

/// The software Settings menu opened by pushing the encoder. The encoder rotates the highlight and
/// pushes to change a row; every row is also directly clickable. MIDI-backed rows send their CC to
/// the device; hardware-only rows are labelled and do not pretend to reach it.
struct SettingsMenuView: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("SETTINGS").font(.headline)
                Spacer()
                Button("Back to editor") { controller.closeSettings() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(DeviceSettings.all.enumerated()), id: \.element.id) { index, setting in
                            row(index, setting).id(index)
                            Divider().opacity(0.4)
                        }
                    }
                }
                .onChange(of: controller.settingsIndex) { _, newValue in
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(newValue, anchor: .center) }
                }
            }

            Divider()
            Text("Rotate the encoder to move · push to change a row · MIDI rows reach the device")
                .font(.caption2).foregroundStyle(.secondary).padding(8)
        }
        .frame(width: 480, height: 560)
    }

    @ViewBuilder private func row(_ index: Int, _ setting: DeviceSetting) -> some View {
        let selected = controller.settingsIndex == index
        HStack(spacing: 10) {
            Text(setting.title)
                .fontWeight(selected ? .semibold : .regular)
                .frame(width: 150, alignment: .leading)
            editor(setting)
            Spacer(minLength: 6)
            badge(setting)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(selected ? Theme.ledBlue.opacity(0.18) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { controller.settingsIndex = index }
    }

    @ViewBuilder private func editor(_ setting: DeviceSetting) -> some View {
        switch setting.control {
        case .midiEnum(let id):
            if case .discrete(let bands) = ParameterRegistry.definition(id).kind {
                Picker("", selection: Binding(
                    get: { ValueCodec.band(for: controller.value(id), in: bands).index },
                    set: { controller.setValue(id, bands[$0].sendValue) })) {
                        ForEach(bands.indices, id: \.self) { Text(bands[$0].name).tag($0) }
                    }
                    .labelsHidden().frame(width: 170)
            }
        case .midiValue(let id):
            let definition = ParameterRegistry.definition(id)
            HStack(spacing: 8) {
                Slider(value: Binding(
                    get: { Double(controller.value(id)) },
                    set: { controller.setValue(id, ValueCodec.clamp(Int($0.rounded()))) }), in: 0...127)
                    .frame(width: 130)
                Text(ValueCodec.display(controller.value(id), for: definition))
                    .font(.caption.monospacedDigit()).frame(width: 52, alignment: .trailing)
            }
        case .midiToggle(let id) where PanelKey.key(for: id) != nil:
            KeyStateBadge(key: PanelKey.key(for: id)!)
        case .midiToggle(let id):
            Toggle("", isOn: Binding(
                get: { ValueCodec.isOn(controller.value(id)) },
                set: { controller.setValue(id, $0 ? 127 : 0) }))
                .labelsHidden()
        case .hardwareOnly(let note):
            Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    @ViewBuilder private func badge(_ setting: DeviceSetting) -> some View {
        if setting.isRemote {
            Text("MIDI").font(.caption2.bold()).foregroundStyle(.green)
        } else {
            Text("Hardware only").font(.caption2.bold()).foregroundStyle(.orange)
        }
    }
}
