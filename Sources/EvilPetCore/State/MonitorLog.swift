import Foundation

/// One line in the MIDI monitor.
public struct MonitorEntry: Identifiable, Sendable, Equatable {
    public enum Direction: String, Sendable {
        case outgoing = "OUT"
        case incoming = "IN"
        /// Incoming THRU copy of something the app sent; dropped.
        case echo = "ECHO"
        /// Incoming but filtered (wrong channel, unmapped CC, realtime).
        case ignored = "SKIP"
    }

    public let id: Int
    public let time: Date
    public let direction: Direction
    public let text: String
}

/// Fixed-capacity ring of monitor entries, newest last.
public struct MonitorLog: Sendable {
    public let capacity: Int
    public private(set) var entries: [MonitorEntry] = []
    private var nextID = 0

    public init(capacity: Int = 500) {
        self.capacity = capacity
    }

    public mutating func append(_ direction: MonitorEntry.Direction, _ text: String, at time: Date = Date()) {
        entries.append(MonitorEntry(id: nextID, time: time, direction: direction, text: text))
        nextID += 1
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }

    public mutating func clear() { entries.removeAll() }
}

/// Running counters shown in diagnostics.
public struct MIDIStatistics: Sendable, Equatable {
    public var sent = 0
    public var received = 0
    public var echoesSuppressed = 0
    public var coalesced = 0
    public var ignoredChannel = 0
    public var unmappedCC = 0
    public var sendFailures = 0
    public var clockTicks = 0

    public init() {}
}
