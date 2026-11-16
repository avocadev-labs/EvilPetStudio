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
    /// Allow sending CC97, which is outside the manual chart. (Before the chart listed CC58/59 this
    /// also gated them; the stored key name is kept so saved preferences still decode.)
    public var enableReservedCCs = false
    /// Reconnect saved ports automatically when they reappear.
    public var autoReconnect = true
    /// PLAY key mode: true = tap on / tap off, false = plays while held. Saved so a relaunch or
    /// rebuild never silently switches PLAY back to momentary.
    public var playLatch = false
    /// Velocity for the PLAY key's note 60 (CC58 method only).
    public var playVelocity: Int = 100
    /// What PLAY / STOP send. CC58 stays the default so a PET without fw 1.72 + RX TRANSPORT ON,
    /// or settings saved by an older version, keeps working unchanged.
    public var playbackMethod: PlaybackMethod = .playEnableCC
    /// The MIDI message learned from the hardware as its PLAY/playback indicator.
    /// Nil until the user runs a "Learn PLAY" pass; never assumed.
    public var learnedPlay: PlayTrigger?
    /// Hold a power-management assertion while playback is active. Off by default.
    public var preventSleepWhilePlaying = false
    /// Transmit MIDI Clock (0xF8) at 24 PPQN to the connected output. Off by default so the app
    /// never adds a second clock when another source already drives the device.
    public var sendMidiClock = false
    /// Tempo for the generated MIDI Clock, in BPM.
    public var clockBPM: Double = 120

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case inputID, inputName, outputID, outputName, channel, receiveAnyChannel
        case throttleMilliseconds, echoWindowMilliseconds, useVirtualDevice
        case enableReservedCCs, autoReconnect, playLatch, playVelocity, playbackMethod, learnedPlay, preventSleepWhilePlaying
        case sendMidiClock, clockBPM
    }

    /// Decodes tolerantly: any key missing from older stored preferences falls back to its
    /// default instead of failing the whole decode (which would wipe saved ports/channel).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MIDISettings()
        inputID = try c.decodeIfPresent(Int32.self, forKey: .inputID)
        inputName = try c.decodeIfPresent(String.self, forKey: .inputName)
        outputID = try c.decodeIfPresent(Int32.self, forKey: .outputID)
        outputName = try c.decodeIfPresent(String.self, forKey: .outputName)
        channel = try c.decodeIfPresent(Int.self, forKey: .channel) ?? d.channel
        receiveAnyChannel = try c.decodeIfPresent(Bool.self, forKey: .receiveAnyChannel) ?? d.receiveAnyChannel
        throttleMilliseconds = try c.decodeIfPresent(Double.self, forKey: .throttleMilliseconds) ?? d.throttleMilliseconds
        echoWindowMilliseconds = try c.decodeIfPresent(Double.self, forKey: .echoWindowMilliseconds) ?? d.echoWindowMilliseconds
        useVirtualDevice = try c.decodeIfPresent(Bool.self, forKey: .useVirtualDevice) ?? d.useVirtualDevice
        enableReservedCCs = try c.decodeIfPresent(Bool.self, forKey: .enableReservedCCs) ?? d.enableReservedCCs
        autoReconnect = try c.decodeIfPresent(Bool.self, forKey: .autoReconnect) ?? d.autoReconnect
        playLatch = try c.decodeIfPresent(Bool.self, forKey: .playLatch) ?? d.playLatch
        playVelocity = try c.decodeIfPresent(Int.self, forKey: .playVelocity) ?? d.playVelocity
        // An unknown stored method (a newer build's case) falls back too, instead of failing the decode.
        playbackMethod = (try? c.decodeIfPresent(PlaybackMethod.self, forKey: .playbackMethod)) ?? d.playbackMethod
        learnedPlay = try c.decodeIfPresent(PlayTrigger.self, forKey: .learnedPlay)
        preventSleepWhilePlaying = try c.decodeIfPresent(Bool.self, forKey: .preventSleepWhilePlaying) ?? d.preventSleepWhilePlaying
        sendMidiClock = try c.decodeIfPresent(Bool.self, forKey: .sendMidiClock) ?? d.sendMidiClock
        clockBPM = try c.decodeIfPresent(Double.self, forKey: .clockBPM) ?? d.clockBPM
    }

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
        copy.clockBPM = clockBPM.isFinite ? min(max(clockBPM, 20), 300) : 120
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
    public static let softwareLFOsKey = "softwareLFOs.v1"
}
