import EvilPetCore
import SwiftUI

/// Derives the menu-bar indicator state from the controller. Activity is based only on
/// real incoming MIDI; playback is reported only when the learned PLAY message confirms it.
struct MenuBarStatus {
    /// How recent an incoming message counts as "activity" for the green pulse.
    static let activityWindow: TimeInterval = 0.6

    enum Level {
        /// No MIDI input available (interface missing).
        case disconnected
        /// Connected but no recent incoming traffic.
        case idle
        /// Recent incoming MIDI (knob moves, notes) within the activity window.
        case active
        /// The learned PLAY message says playback is running.
        case playing
    }

    let level: Level

    @MainActor
    init(controller: StudioController, now: Date = Date()) {
        let hasInput = controller.connectedInputID != nil
        let recent = controller.lastIncoming.map { now.timeIntervalSince($0.at) < Self.activityWindow } ?? false
        if !hasInput {
            level = .disconnected
        } else if controller.playbackActive {
            level = .playing
        } else if recent {
            level = .active
        } else {
            level = .idle
        }
    }

    var color: Color {
        switch level {
        case .disconnected: return .red
        case .idle: return .secondary
        case .active, .playing: return .green
        }
    }

    /// True while the dot should animate (playing or a fresh pulse).
    var animates: Bool { level == .playing || level == .active }

    var text: String {
        switch level {
        case .disconnected: return "Disconnected"
        case .idle: return "Connected · idle"
        case .active: return "MIDI activity"
        case .playing: return "Playing"
        }
    }
}
