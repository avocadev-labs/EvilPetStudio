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

    /// Single-key shortcut (Q W E T Y; Capabilities has none), handled by `WindowActivationMonitor`.
    var shortcutLetter: String? { EditorShortcut.tabLetters[Self.allCases.firstIndex(of: self)!] }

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

/// Compact chrome for the EVLPT popover: smaller tab labels, shortcut letters only in tooltips.
private struct CompactChromeKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var compactChrome: Bool {
        get { self[CompactChromeKey.self] }
        set { self[CompactChromeKey.self] = newValue }
    }
}

/// Compact horizontal tab strip, with an optional trailing accessory (hidden when it does not fit).
struct TabBar<Accessory: View>: View {
    @Binding var selection: Page
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Page.allCases) { page in
                TabButton(page: page, isSelected: page == selection) { selection = page }
            }
            Spacer(minLength: 0)
            ViewThatFits { accessory; EmptyView() }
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
    @Environment(\.compactChrome) private var compact

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Label(page.rawValue, systemImage: page.symbol)
                    .font(.system(size: compact ? 10.5 : 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
                if !compact, let letter = page.shortcutLetter {
                    Text(letter)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.secondary.opacity(0.7))
                        .padding(.horizontal, 3)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
                }
            }
                .padding(.horizontal, compact ? 6 : 10)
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
        .help(page.shortcutLetter.map { "\(page.rawValue) — press \($0)" } ?? page.rawValue)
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
    @Environment(\.compactChrome) private var compact

    var body: some View {
        VStack(spacing: 0) {
            MIDIConnectionPanel()
            Divider()
            Picker("", selection: $section) {
                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .controlSize(compact ? .small : .regular)
            .padding(.vertical, compact ? 5 : 8)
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
    @Environment(\.compactChrome) private var compact

    var body: some View {
        let inset: CGFloat = compact ? 10 : 16
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Device Settings Menu…") { controller.openSettings() }
                    .help("The EVIL PET's own SETTINGS menu, navigated as on the hardware.")
            }
            .controlSize(compact ? .small : .regular)
            .padding(.horizontal, inset)
            .padding(.top, compact ? 6 : 10)
            GroupBox { CardSettingsView().padding(compact ? 2 : 6) }
                .padding(.horizontal, inset)
                .padding(.top, compact ? 6 : 8)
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
