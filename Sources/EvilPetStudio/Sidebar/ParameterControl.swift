import EvilPetCore
import SwiftUI

/// Fast editor for one parameter: slider for amounts, dropdown for types, switch for toggles.
/// Double-click the name to reset; the star pins it to Favorites.
struct ParameterControl: View {
    @EnvironmentObject private var controller: StudioController
    let id: ParameterID
    var isShiftLayer = false

    var body: some View {
        let definition = ParameterRegistry.definition(id)
        let value = controller.value(id)
        let sendable = controller.isSendable(id)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle().fill(Theme.originColor(controller.origin(id))).frame(width: 6, height: 6)
                    .help(Theme.originHelp(controller.origin(id)))
                Text(isShiftLayer ? "SHIFT · \(definition.name)" : definition.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isShiftLayer ? Theme.ledRed : .primary)
                    .onTapGesture(count: 2) { controller.reset(id) }
                Text("CC\(definition.cc)").font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                if !definition.provenance.isManualDocumented {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 9)).foregroundStyle(.orange)
                        .help("Not in the manual chart: handled by the firmware's CC map (1.63 and 1.72), not yet confirmed on hardware.")
                }
                Spacer(minLength: 4)
                Text(ValueCodec.display(value, for: definition))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                Button { controller.toggleFavorite(id) } label: {
                    Image(systemName: controller.isFavorite(id) ? "star.fill" : "star")
                        .foregroundStyle(controller.isFavorite(id) ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
                .help(controller.isFavorite(id) ? "Remove from Favorites" : "Pin to Favorites")
            }
            editor(definition, value: value)
                .disabled(!sendable)
        }
        .help(helpText(definition, sendable: sendable))
    }

    @ViewBuilder
    private func editor(_ definition: ParameterDefinition, value: UInt8) -> some View {
        switch definition.kind {
        case .discrete(let bands):
            Picker("", selection: Binding(
                get: { ValueCodec.band(for: value, in: bands).index },
                set: { controller.selectOption(id, index: $0) })) {
                ForEach(bands.indices, id: \.self) { index in
                    Text("\(bands[index].name)   \(bands[index].range.lowerBound)–\(bands[index].range.upperBound)").tag(index)
                }
            }
            .labelsHidden()
        case .toggle where PanelKey.key(for: id) != nil:
            KeyStateBadge(key: PanelKey.key(for: id)!)
        case .toggle:
            Toggle(isOn: Binding(get: { ValueCodec.isOn(value) },
                                 set: { controller.setValue(id, ValueCodec.toggleValue($0)) })) {
                Text(ValueCodec.isOn(value) ? "ON (127)" : "OFF (0)").font(.caption)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        default:
            Slider(value: Binding(get: { Double(value) }, set: { controller.setValue(id, ValueCodec.clamp(Int($0.rounded()))) }),
                   in: 0...127)
                .controlSize(.small)
                .tint(isShiftLayer ? Theme.ledRed : Theme.ledBlue)
                .scrollAdjustable(value: value) { controller.setValue(id, $0) }
        }
    }

    private func helpText(_ definition: ParameterDefinition, sendable: Bool) -> String {
        var parts = ["\(definition.name), CC\(definition.cc)."]
        if let note = definition.note { parts.append(note) }
        if !sendable { parts.append("Disabled: enable undocumented CCs in Setup to send this.") }
        return parts.joined(separator: " ")
    }
}

/// A primary control with its SHIFT partner beside it.
struct SurfaceRowView: View {
    let row: SurfaceRow

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ParameterControl(id: row.primary)
            if let shift = row.shift {
                ParameterControl(id: shift, isShiftLayer: true)
            }
        }
    }
}

struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.compactChrome) private var compact

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            Text(title.uppercased()).font(.system(size: compact ? 10.5 : 12, weight: .heavy).italic()).foregroundStyle(Theme.ink.opacity(0.85))
            content
        }
        .padding(compact ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.enclosure.opacity(0.28)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.enclosureEdge.opacity(0.6), lineWidth: 1))
    }
}

/// Every MIDI-controllable parameter, organised by section, primary and SHIFT side by side.
struct SurfacePage: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.compactChrome) private var compact

    var body: some View {
        let spacing: CGFloat = compact ? 8 : 14
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 440), spacing: spacing, alignment: .top)], alignment: .leading, spacing: spacing) {
                SectionCard(title: "Keyboard") { NoteKeyboardView() }
                ForEach(SurfaceLayout.sections) { section in
                    SectionCard(title: section.title) {
                        ForEach(section.rows) { SurfaceRowView(row: $0) }
                        if section.title.hasPrefix("Undocumented"), !controller.settings.enableReservedCCs {
                            Toggle("Enable undocumented CC97", isOn: $controller.settings.enableReservedCCs)
                                .font(.caption)
                        }
                    }
                }
            }
            .padding(compact ? 10 : 16)
            .controlSize(compact ? .small : .regular)
        }
    }
}

/// User-pinned controls for one-glance access.
struct FavoritesPage: View {
    @EnvironmentObject private var controller: StudioController
    @Environment(\.compactChrome) private var compact

    var body: some View {
        let spacing: CGFloat = compact ? 8 : 14
        ScrollView {
            if controller.favorites.isEmpty {
                Text("No favorites yet. Click the ☆ next to any control on the Control Surface to pin it here.")
                    .foregroundStyle(.secondary).padding(compact ? 24 : 40)
            }
            // Three cards across in the popover, two or more in the window.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 210 : 300), spacing: spacing, alignment: .top)],
                      alignment: .leading, spacing: spacing) {
                ForEach(controller.favorites, id: \.self) { id in
                    SectionCard(title: ParameterRegistry.definition(id).group.rawValue) {
                        ParameterControl(id: id)
                        HStack {
                            Button { controller.moveFavorite(id, by: -1) } label: { Image(systemName: "arrow.left") }
                            Button { controller.moveFavorite(id, by: 1) } label: { Image(systemName: "arrow.right") }
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .controlSize(compact ? .mini : .regular)
                    }
                }
            }
            .padding(compact ? 10 : 16)
            .controlSize(compact ? .small : .regular)
        }
    }
}
