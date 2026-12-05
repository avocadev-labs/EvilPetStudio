/// Key for per-controller bookkeeping: one CC number on one channel.
public struct CCKey: Hashable, Sendable {
    public let channel: UInt8
    public let controller: UInt8

    public init(channel: UInt8, controller: UInt8) {
        self.channel = channel
        self.controller = controller
    }
}

/// Prevents MIDI feedback loops.
///
/// The EVIL PET's MIDI THRU is ON by default, so every CC the app sends can come straight
/// back on the input. Each outgoing CC is remembered for a short window; an incoming CC with
/// the same channel, number and value inside that window is classified as an echo and must
/// not be treated as a hardware knob move (and is never re-transmitted).
public struct EchoSuppressor: Sendable {
    /// Seconds an outgoing value stays eligible to be matched as an echo.
    public var window: Double
    private var sent: [CCKey: [(value: UInt8, time: Double)]] = [:]

    public init(window: Double) {
        self.window = window
    }

    /// Records a value just transmitted.
    public mutating func didSend(_ key: CCKey, value: UInt8, at time: Double) {
        var entries = prune(sent[key] ?? [], now: time)
        entries.append((value, time))
        sent[key] = entries
    }

    /// Returns true (and consumes the record) when an incoming CC is our own echo.
    public mutating func isEcho(_ key: CCKey, value: UInt8, at time: Double) -> Bool {
        var entries = prune(sent[key] ?? [], now: time)
        defer { sent[key] = entries.isEmpty ? nil : entries }
        guard let index = entries.firstIndex(where: { $0.value == value }) else { return false }
        // Earlier unmatched values were lost or filtered upstream; drop them too.
        entries.removeFirst(index + 1)
        return true
    }

    public mutating func reset() { sent.removeAll() }

    private func prune(_ entries: [(value: UInt8, time: Double)], now: Double) -> [(value: UInt8, time: Double)] {
        entries.filter { now - $0.time <= window }
    }
}
