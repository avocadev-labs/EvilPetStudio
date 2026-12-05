import Foundation

/// The plug-in instances subscribed to the link, and what each has already been sent.
/// The app describes its whole panel as a set of keyed messages; each subscriber receives only
/// the keys whose bytes changed since its last update, so a new (or resynced) one gets everything.
public struct LinkSubscribers: Sendable {
    private struct Subscriber: Sendable {
        var lastSeen: Date
        var sent: [String: Data] = [:]
        var lastHello: Date?
    }

    private var subscribers: [UInt16: Subscriber] = [:]

    public init() {}

    public var ports: [UInt16] { subscribers.keys.sorted() }
    public var isEmpty: Bool { subscribers.isEmpty }

    /// Subscribes `port` or renews its lease. Returns true for a new subscriber.
    @discardableResult
    public mutating func discover(_ port: UInt16, at now: Date) -> Bool {
        let isNew = subscribers[port] == nil
        subscribers[port, default: Subscriber(lastSeen: now)].lastSeen = now
        return isNew
    }

    /// Forgets what `port` was sent, so the next update resends everything.
    public mutating func resync(_ port: UInt16) { subscribers[port]?.sent = [:] }

    public mutating func remove(_ port: UInt16) { subscribers[port] = nil }

    /// Drops subscribers whose lease ran out. Returns the dropped ports.
    @discardableResult
    public mutating func expire(at now: Date, lease: TimeInterval = LinkProtocol.leaseSeconds) -> [UInt16] {
        let lapsed = subscribers.filter { now.timeIntervalSince($0.value.lastSeen) > lease }.map(\.key)
        lapsed.forEach { subscribers[$0] = nil }
        return lapsed.sorted()
    }

    /// The datagrams `port` still needs: the hello first (when due), then every keyed message
    /// that differs from what it was sent. Marks them as sent.
    /// - Parameters:
    ///   - snapshot: the full panel state, keyed (e.g. "param:pitch", "knob:3").
    ///   - hello: the heartbeat, sent at least every `LinkProtocol.helloInterval`.
    public mutating func pending(for port: UInt16, snapshot: [String: OSCMessage], hello: OSCMessage,
                                 at now: Date) -> [Data] {
        guard var subscriber = subscribers[port] else { return [] }
        var datagrams: [Data] = []
        // The hello leads, so a plug-in that just (re)linked accepts the state that follows.
        if subscriber.sent.isEmpty || subscriber.lastHello.map({ now.timeIntervalSince($0) >= LinkProtocol.helloInterval }) ?? true {
            datagrams.append(hello.encoded)
            subscriber.lastHello = now
        }
        for (key, message) in snapshot.sorted(by: { $0.key < $1.key }) {
            let bytes = message.encoded
            if subscriber.sent[key] != bytes {
                datagrams.append(bytes)
                subscriber.sent[key] = bytes
            }
        }
        subscribers[port] = subscriber
        return datagrams
    }
}
