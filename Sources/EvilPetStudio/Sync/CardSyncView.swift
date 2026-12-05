import EvilPetCore
import SwiftUI

/// CLOUDY.WAV sheet: status, Preview Changes, and the exact list of what Sync will copy, replace,
/// rename or delete. Destructive items and conflicts do nothing until the user ticks or resolves them.
struct CardSyncView: View {
    @ObservedObject var model = CardSyncModel.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .padding(16)
        .frame(minWidth: 620, idealWidth: 680, minHeight: 460, idealHeight: 560)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("CLOUDY.WAV").font(CardStyle.legend(16))
                Text("EVIL PET SD CARD SYNC").font(CardStyle.legend(11)).opacity(0.6)
                Spacer()
                Text(statusText).font(.callout.weight(.medium)).foregroundStyle(statusColor)
            }
            HStack(spacing: 6) {
                Text("Mirror:").foregroundStyle(.secondary)
                Text(model.mirror.path).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Button("Change…") { model.chooseMirror() }.disabled(model.isBusy)
            }
            .font(.caption)
            HStack(spacing: 16) {
                Text("Last successful sync: \(model.lastSuccessfulSync.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "never")")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("Preview when the card is inserted", isOn: $model.previewOnInsert)
                Toggle("…and copy new files automatically", isOn: $model.copyAdditionsOnInsert)
                    .disabled(!model.previewOnInsert)
                    .help("Only new files and folders. Replacements, renames and deletions always wait for you.")
            }
            .toggleStyle(.checkbox)
            .font(.caption)
        }
    }

    private var statusText: String {
        switch model.phase {
        case .noCard: return "No EVIL PET card"
        case .idle: return "Card ready"
        case .scanning: return "Scanning…"
        case .preview: return model.plan.map { "\($0.actions.count) change(s), \($0.conflicts.count) conflict(s)" } ?? ""
        case .applying: return "Syncing — don't remove the card"
        case .finished: return model.report == nil ? "In sync" : "Sync complete"
        case .failed: return "Needs attention"
        }
    }

    private var statusColor: Color {
        switch model.phase {
        case .finished: return .green
        case .failed: return .red
        case .applying, .preview: return .orange
        default: return .secondary
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if case .failed(let message) = model.phase {
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        }
        if let plan = model.plan {
            PlanList(plan: plan, model: model)
        } else if let report = model.report {
            ReportList(report: report)
        } else {
            VStack(spacing: 8) {
                Spacer()
                if model.isBusy { ProgressView() }
                Text(placeholder).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var placeholder: String {
        switch model.phase {
        case .noCard: return "Insert the EVIL PET's microSD card (named EVILPET or Evil Pet)."
        case .finished: return "The card and the mirror match."
        default: return "Preview Changes scans both sides and shows every file that would change.\nNothing is written until you press Sync."
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button("Backups…") { model.revealBackups() }
                .help("Everything replaced or deleted is copied here first, with a journal of each sync")
            Spacer()
            if let plan = model.plan {
                let pending = plan.actions.filter(model.willApply).count + model.resolutions.values.filter { $0 != .skip }.count
                Text("\(pending) will be applied").font(.caption).foregroundStyle(.secondary)
            }
            Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Preview Changes") { model.preview() }
                .disabled(model.card == nil || model.isBusy)
            Button("Sync") { model.sync() }
                .keyboardShortcut(.defaultAction)
                .disabled(model.phase != .preview)
        }
    }
}

/// The preview, grouped by what happens.
private struct PlanList: View {
    let plan: SyncPlan
    @ObservedObject var model: CardSyncModel

    var body: some View {
        List {
            if !plan.warnings.isEmpty {
                Section("Warnings") {
                    ForEach(plan.warnings) { Label($0.message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
            }
            if !plan.conflicts.isEmpty {
                Section("Conflicts — choose a version (skipped by default)") {
                    ForEach(plan.conflicts) { conflict in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(conflict.path)
                                Text(conflict.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("", selection: binding(for: conflict)) {
                                ForEach(SyncResolution.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                    }
                }
            }
            section("Needs your confirmation", plan.actions.filter(\.needsConfirmation), confirmable: true)
            section("Copy to Card", plan.actions.filter { !$0.needsConfirmation && $0.target == .card }, confirmable: false)
            section("Copy to Mac", plan.actions.filter { !$0.needsConfirmation && $0.target == .mac }, confirmable: false)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ actions: [SyncAction], confirmable: Bool) -> some View {
        if !actions.isEmpty {
            Section("\(title) (\(actions.count))") {
                ForEach(actions) { action in
                    HStack(alignment: .firstTextBaseline) {
                        if confirmable {
                            Toggle("", isOn: confirmation(for: action)).labelsHidden().toggleStyle(.checkbox)
                        }
                        Text("\(action.operation.verb) on \(action.target.title)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(action.needsConfirmation ? .orange : .secondary)
                            .frame(width: 130, alignment: .leading)
                        VStack(alignment: .leading) {
                            Text(describe(action.operation))
                            Text(action.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func describe(_ operation: SyncOperation) -> String {
        if case .rename(let from, let to) = operation { return "\(from) → \(to)" }
        return operation.path
    }

    private func confirmation(for action: SyncAction) -> Binding<Bool> {
        Binding(get: { model.confirmed.contains(action.id) },
                set: { if $0 { model.confirmed.insert(action.id) } else { model.confirmed.remove(action.id) } })
    }

    private func binding(for conflict: SyncConflict) -> Binding<SyncResolution> {
        Binding(get: { model.resolutions[conflict.id] ?? .skip }, set: { model.resolutions[conflict.id] = $0 })
    }
}

/// What the last Sync did.
private struct ReportList: View {
    let report: SyncReport

    var body: some View {
        List {
            if let stopped = report.stopped { Label(stopped, systemImage: "eject").foregroundStyle(.red) }
            outcomes("Failed", report.failed, color: .red)
            outcomes("Skipped", report.skipped, color: .orange)
            outcomes("Applied", report.applied, color: .green)
        }
    }

    @ViewBuilder
    private func outcomes(_ title: String, _ items: [SyncOutcome], color: Color) -> some View {
        if !items.isEmpty {
            Section("\(title) (\(items.count))") {
                ForEach(items, id: \.action.id) { outcome in
                    VStack(alignment: .leading) {
                        Text("\(outcome.action.operation.verb) on \(outcome.action.target.title): \(outcome.action.operation.path)")
                            .foregroundStyle(color)
                        if let detail = outcome.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                        if let backup = outcome.backup { Text("Backed up: \(backup)").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
    }
}
