import EvilPetCore
import SwiftUI

/// Top-level tabs shown in the compact bar under the title bar.
enum Page: String, CaseIterable, Identifiable {
    case panel = "Panel"
    case surface = "Control Surface"
    case favorites = "Favorites"
    case capabilities = "Capabilities"
    case midi = "MIDI"
    case settings = "Settings"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .panel: return "slider.horizontal.below.square.filled.and.square"
        case .surface: return "dial.medium"
        case .favorites: return "star"
        case .capabilities: return "checklist"
        case .midi: return "waveform.path.ecg"
        case .settings: return "gearshape"
        }
    }
}

/// Compact horizontal tab strip.
struct TabBar: View {
    @Binding var selection: Page

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Page.allCases) { page in
                TabButton(page: page, isSelected: page == selection) { selection = page }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.bar)
    }
}

private struct TabButton: View {
    let page: Page
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(page.rawValue, systemImage: page.symbol)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(isSelected ? 0.11 : hovering ? 0.05 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hovering = $0 }
    }
}

/// MIDI tab: the traffic monitor and the diagnostics tools, switchable in place.
struct MIDIPage: View {
    enum Section: String, CaseIterable, Identifiable {
        case monitor = "Monitor"
        case diagnostics = "Diagnostics"
        var id: String { rawValue }
    }

    @State private var section: Section = .monitor

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.vertical, 8)
            Divider()
            KeepAliveStack(selection: section) { item in
                switch item {
                case .monitor: MonitorPage()
                case .diagnostics: DiagnosticsWindow()
                }
            }
        }
    }
}

/// Settings tab: connection/timing setup plus an entry to the device's own settings menu.
struct SettingsPage: View {
    @EnvironmentObject private var controller: StudioController

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Device Settings Menu…") { controller.openSettings() }
                    .help("The EVIL PET's own SETTINGS menu, navigated as on the hardware.")
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            SetupPage()
        }
    }
}

/// Mounts each page the first time it is shown and keeps it alive afterwards, so switching
/// tabs preserves scroll positions, text fields and other view-local state.
struct KeepAliveStack<Item: Hashable & CaseIterable, Content: View>: View where Item.AllCases: RandomAccessCollection {
    let selection: Item
    @ViewBuilder let content: (Item) -> Content
    @State private var visited: Set<Item> = []

    var body: some View {
        ZStack {
            ForEach(Array(Item.allCases), id: \.self) { item in
                if visited.contains(item) || item == selection {
                    let active = item == selection
                    content(item)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(active ? 1 : 0)
                        .allowsHitTesting(active)
                        .accessibilityHidden(!active)
                        .zIndex(active ? 1 : 0)
                }
            }
        }
        .onAppear { visited.insert(selection) }
        .onChange(of: selection) { _, newValue in visited.insert(newValue) }
    }
}
