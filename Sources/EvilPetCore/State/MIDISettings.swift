import Foundation

/// Persistent MIDI preferences. Decoding goes through `validated()` so corrupt or hand-edited
/// preferences can never put out-of-range values into the core.
public struct MIDISettings: Codable, Equatable, Sendable {
    public var inputID: Int32?
    public var inputName: String?
    public var outputID: Int32?
    public var outputName: String?
    /// MIDI channel 1…16 used for sending (the EVIL PET's MIDI CHANNEL setting).
    public var channel: Int = 1
    /// Accept incoming CCs on any channel (needed when the device is set to ANY).
    public var receiveAnyChannel = false
    /// Minimum milliseconds between two sends of the same CC.
    public var throttleMilliseconds: Double = 10
    /// Milliseconds during which an incoming identical CC counts as our own THRU echo.
    public var echoWindowMilliseconds: Double = 300
    /// Talk to the in-process virtual device instead of CoreMIDI.
    public var useVirtualDevice = false
    /// Allow sending CC58/59/97, which release notes only call "reserved".
    public var enableReservedCCs = false
    /// Reconnect saved ports automatically when they reappear.
    public var autoReconnect = true
    /// Velocity for the PLAY key's note 60.
    public var playVelocity: Int = 100

    public init() {}

    public static let channelRange = 1...16
    public static let throttleRange = 0.0...200.0
    public static let echoWindowRange = 20.0...2000.0

    /// 0-based channel for the wire.
    public var wireChannel: UInt8 { UInt8(channel - 1) }

    /// Returns a copy with every field clamped to its valid range.
    public func validated() -> MIDISettings {
        var copy = self
        copy.channel = min(max(channel, Self.channelRange.lowerBound), Self.channelRange.upperBound)
        copy.throttleMilliseconds = throttleMilliseconds.isFinite
            ? min(max(throttleMilliseconds, Self.throttleRange.lowerBound), Self.throttleRange.upperBound) : 10
        copy.echoWindowMilliseconds = echoWindowMilliseconds.isFinite
            ? min(max(echoWindowMilliseconds, Self.echoWindowRange.lowerBound), Self.echoWindowRange.upperBound) : 300
        copy.playVelocity = min(max(playVelocity, 1), 127)
        return copy
    }
}

/// Loads and saves `Codable` values as JSON in UserDefaults.
public struct PreferenceStore: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Returns the stored value, or nil when missing or undecodable.
    public func load<Value: Decodable>(_ type: Value.Type, key: String) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    public func save<Value: Encodable>(_ value: Value, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    public static let settingsKey = "midiSettings.v1"
    public static let lastStateKey = "lastParameterState.v1"
    public static let favoritesKey = "favorites.v1"
}
