import Foundation

/// Adapter vs EVIL PET presence. The PET sends no Active Sensing (0xFE), no clock and has no SysEx
/// identity reply (manual chart; 2026-10-28 captures held only CCs, notes and the THRU echo), so the
/// only proof of the device is MIDI actually arriving from it. Silence never means "disconnected".
public struct ConnectionPresence: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        /// The USB-MIDI adapter itself is not available.
        case disconnected
        /// Adapter available; nothing from the PET recently (it may simply be idle).
        case notVerified
        /// MIDI from the PET arrived within `activeWindow`.
        case active
    }

    /// What the hardware panel shows. Unlike `state` it never lapses with silence: the PET counts as
    /// connected once it was heard during this adapter connection, and only the adapter going offline
    /// (a CoreMIDI port event) ends that.
    public enum HardwareStatus: Equatable, Sendable {
        /// MIDI from the PET (its own messages or the THRU echo) arrived since the adapter came online.
        case connected
        /// The adapter is online but nothing has come back from the PET yet.
        case unverified
        /// The USB-MIDI adapter is not available.
        case disconnected
    }

    public let state: State
    /// The adapter's input and output ports are online (CoreMIDI).
    public let adapterConnected: Bool
    /// When the last MIDI message from the PET's port arrived (kept across reconnects; it is a fact).
    public let lastHeard: Date?
    /// The PET was heard at least once since the adapter last came online.
    public let heardThisConnection: Bool

    /// Seconds after the last message during which the PET counts as active.
    public static let activeWindow: TimeInterval = 30

    public static let disconnected = ConnectionPresence(state: .disconnected, adapterConnected: false, lastHeard: nil,
                                                                  heardThisConnection: false)

    /// - Parameters:
    ///   - adapterConnected: CoreMIDI reports the adapter's ports online.
    ///   - adapterSince: when the adapter last came online (messages before that do not count).
    ///   - lastHeard: last message received from the PET's port.
    ///   - now: the current time.
    public static func evaluate(adapterConnected: Bool, adapterSince: Date?, lastHeard: Date?, now: Date) -> ConnectionPresence {
        guard adapterConnected else { return ConnectionPresence(state: .disconnected, adapterConnected: false, lastHeard: lastHeard, heardThisConnection: false)
        }
        let heardThisConnection = lastHeard.map { heard in adapterSince.map { heard >= $0 } ?? true } ?? false
        let recent = lastHeard.map { now.timeIntervalSince($0) <= activeWindow } ?? false
        return ConnectionPresence(state: heardThisConnection && recent ? .active : .notVerified,
                                  adapterConnected: true, lastHeard: lastHeard, heardThisConnection: heardThisConnection)
    }

    public var hardwareStatus: HardwareStatus {
        guard adapterConnected else { return .disconnected }
        return heardThisConnection ? .connected : .unverified
    }

    /// "EVIL PET Active", "EVIL PET Not Verified" or "Disconnected".
    public var title: String {
        switch state {
        case .disconnected: return "Disconnected"
        case .notVerified: return "EVIL PET Not Verified"
        case .active: return "EVIL PET Active"
        }
    }
}
