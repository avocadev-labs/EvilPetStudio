/// Rate-limits outgoing CCs per controller while guaranteeing the last value is delivered.
///
/// Dragging a knob can generate hundreds of changes per second. The first change after a
/// quiet period goes out immediately; changes inside `minInterval` replace a single pending
/// value that `due(at:)` releases once the interval has elapsed. Repeating the value last
/// sent is suppressed.
public struct CCThrottle: Sendable {
    /// Minimum seconds between two transmissions of the same controller. 0 disables throttling.
    public var minInterval: Double
    private var lastSent: [CCKey: (value: UInt8?, time: Double)] = [:]
    private var pending: [CCKey: UInt8] = [:]
    /// Number of intermediate values replaced before they were sent.
    public private(set) var coalescedCount = 0

    public init(minInterval: Double) {
        self.minInterval = minInterval
    }

    /// Offers a new value.
    /// - Parameters:
    ///   - key: Channel and controller.
    ///   - value: New 7-bit value.
    ///   - time: Monotonic time in seconds.
    /// - Returns: The value to transmit now, or nil when it was deferred or redundant.
    public mutating func submit(_ key: CCKey, value: UInt8, at time: Double) -> UInt8? {
        if let last = lastSent[key] {
            if last.value == value, pending[key] == nil { return nil }
            if time - last.time < minInterval {
                if pending.updateValue(value, forKey: key) != nil { coalescedCount += 1 }
                if last.value == value { pending[key] = nil }
                return nil
            }
        }
        pending[key] = nil
        lastSent[key] = (value, time)
        return value
    }

    /// Releases pending values whose interval has elapsed, marking them as sent.
    public mutating func due(at time: Double) -> [(key: CCKey, value: UInt8)] {
        var released: [(key: CCKey, value: UInt8)] = []
        for (key, value) in pending {
            let lastTime = lastSent[key]?.time ?? -.infinity
            guard time - lastTime >= minInterval else { continue }
            released.append((key, value))
            lastSent[key] = (value, time)
        }
        for item in released { pending[item.key] = nil }
        return released.sorted { $0.key.controller < $1.key.controller }
    }

    public var hasPending: Bool { !pending.isEmpty }

    /// Forgets the last sent value of one controller, e.g. after the hardware knob took over,
    /// so the next value is transmitted even if it equals what the app sent before.
    public mutating func invalidate(_ key: CCKey) {
        guard let last = lastSent[key] else { return }
        lastSent[key] = (value: nil, time: last.time)
    }

    /// Forgets send history so the next value of every controller is transmitted.
    public mutating func reset() {
        lastSent.removeAll()
        pending.removeAll()
    }
}
