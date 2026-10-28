import EvilPetCore
import SwiftUI

/// Compact software-LFO modulation panel: three independent LFOs, each with a short list of
/// destination + bipolar-depth assignments. Editor-only; the device's own LFOs have no MIDI assign.
struct SoftwareModMatrixView: View {
    /// Destinations not printed on either panel layer.
    private var otherDestinations: [ParameterID] {
        let onPanel = Set(StudioController.modulationDestinations(shiftLayer: false)
            + StudioController.modulationDestinations(shiftLayer: true))
        return StudioController.modulationDestinations.filter { !onPanel.contains($0) }
    }

    @ViewBuilder private func destinationSection(_ title: String, _ ids: [ParameterID]) -> some View {
        if !ids.isEmpty {
            Section(title) {
                ForEach(ids, id: \.self) { id in Text(ParameterRegistry.definition(id).name).tag(id) }
            }
        }
    }

    @EnvironmentObject private var controller: StudioController

    private var index: Int { min(controller.selectedSoftwareLFO, 2) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Software LFOs").font(.headline)
            Text("Editor-only. The app generates these and sends CC values; they are not the "
                 + "EVIL PET's internal LFOs, which have no MIDI assignment command.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            Picker("LFO", selection: $controller.selectedSoftwareLFO) {
                ForEach(0..<3, id: \.self) { i in
                    Text("LFO \(i + 1)\(controller.softwareLFOs[i].enabled ? " ●" : "")").tag(i)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            lfoEditor
        }
        .padding(14)
        .frame(width: 344)
    }

    @ViewBuilder private var lfoEditor: some View {
        let lfo = $controller.softwareLFOs[index]
        Toggle("Enabled", isOn: lfo.enabled)
        WaveformPreview(index: index).frame(height: 44)
        Picker("Waveform", selection: lfo.waveform) {
            ForEach(SoftwareLFO.Waveform.allCases) { Text($0.rawValue.capitalized).tag($0) }
        }
        Toggle("Sync to MIDI Clock", isOn: lfo.synced)
        if lfo.wrappedValue.synced {
            Picker("Division", selection: lfo.division) {
                ForEach(ClockDivision.allCases) { Text($0.rawValue).tag($0) }
            }
            Text(clockStatus).font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("Rate: \(lfo.wrappedValue.rateHz, specifier: "%.2f") Hz").font(.caption)
                Slider(value: lfo.rateHz, in: 0.05...10)
            }
        }

        Divider()
        Text("Destinations").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        ForEach(lfo.assignments.indices, id: \.self) { ai in
            let assignment = lfo.assignments[ai]
            HStack(spacing: 6) {
                Picker("", selection: assignment.destination) {
                    destinationSection("Panel", StudioController.modulationDestinations(shiftLayer: false))
                    destinationSection("SHIFT layer /…*", StudioController.modulationDestinations(shiftLayer: true))
                    destinationSection("Other", otherDestinations)
                }
                .labelsHidden().frame(width: 118)
                Slider(value: assignment.depthPercent, in: -100...100)
                Text("\(Int(assignment.wrappedValue.depthPercent))%")
                    .font(.caption.monospacedDigit()).frame(width: 42, alignment: .trailing)
                Button {
                    controller.softwareLFOs[index].assignments.remove(at: ai)
                } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
            }
        }
        Button {
            let used = Set(controller.softwareLFOs[index].assignments.map(\.destination))
            let next = StudioController.nextModulationDestination(used: used, shiftLayer: controller.shiftActive)
            controller.softwareLFOs[index].assignments.append(ModAssignment(destination: next))
        } label: {
            Label(controller.shiftActive ? "Add SHIFT-layer destination" : "Add destination", systemImage: "plus")
        }
            .controlSize(.small)
            .help("Adds the next free destination on the active layer. Hold Shift or latch SHIFT for the /…* layer.")
    }

    private var clockStatus: String {
        switch controller.clockSyncStatus {
        case .synced: return "Synced" + (controller.incomingBPM.map { String(format: " · %.1f BPM", $0) } ?? "")
        case .waiting: return "Waiting for MIDI Clock — connect a clock source to the input."
        case .internalFree: return "Free-running"
        }
    }
}

/// A live oscilloscope of one software LFO. It scrolls at the LFO's real frequency using the same
/// phase and waveform as the modulation engine (`liveLFOPhase`), so it shows the modulation actually
/// being sent. It freezes and dims when the LFO is off, and the TimelineView stops when the popover
/// is hidden (the engine keeps running regardless).
struct WaveformPreview: View {
    @EnvironmentObject private var controller: StudioController
    let index: Int

    var body: some View {
        TimelineView(.animation) { context in
            let waveform = controller.softwareLFOs[index].waveform
            let livePhase = controller.liveLFOPhase(index, at: context.date)
            let active = livePhase != nil
            let phase = livePhase ?? 0
            Canvas { graphics, size in
                var path = Path()
                let steps = 96
                for step in 0...steps {
                    let x = Double(step) / Double(steps)
                    let value = Self.sample(waveform, (x + phase).truncatingRemainder(dividingBy: 1))
                    let point = CGPoint(x: x * size.width, y: (0.5 - 0.42 * value) * size.height)
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                graphics.stroke(path, with: .color(active ? .accentColor : .secondary), lineWidth: 1.5)
            }
            .opacity(active ? 1 : 0.4)
            .background(Color.black.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .topTrailing) {
                Text(rateLabel).font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary).padding(3)
            }
        }
    }

    private var rateLabel: String {
        let lfo = controller.softwareLFOs[index]
        if lfo.synced { return controller.incomingBPM != nil ? lfo.division.rawValue : "sync —" }
        return String(format: "%.2f Hz", controller.lfoFrequencyHz(index))
    }

    private static func sample(_ waveform: SoftwareLFO.Waveform, _ phase: Double) -> Double {
        waveform == .random ? (sin(phase * 2 * .pi * 3) > 0 ? 0.6 : -0.6) : StudioController.waveform(waveform, phase)
    }
}

/// Lets the user lock parameters out of RANDOM and INIT.
struct RandomLocksView: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RANDOM / INIT locks").font(.headline)
            Text("Locked parameters are left untouched. MIX and grains volume are always excluded from RANDOM.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(StudioController.soundParameters, id: \.self) { id in
                        Toggle(ParameterRegistry.definition(id).name, isOn: Binding(
                            get: { controller.functionLocks.contains(id) },
                            set: { locked in
                                if locked { controller.functionLocks.insert(id) }
                                else { controller.functionLocks.remove(id) }
                            }))
                    }
                }
            }
            .frame(height: 260)
        }
        .padding(14)
        .frame(width: 280)
    }
}
