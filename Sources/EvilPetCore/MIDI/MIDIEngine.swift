import Foundation

/// Off-main-thread MIDI pipeline: throttled sending, echo classification and statistics.
///
/// All mutable state is confined to `queue`. Results are reported through handlers that are
/// invoked on `queue`; UI code hops to the main thread itself.
public final class MIDIEngine: @unchecked Sendable {
    /// An incoming message after feedback-loop classification.
    public enum Inbound: Sendable, Equatable {
        case message(MIDIMessage)
        /// THRU copy of a CC the app itself sent; must not be applied or re-sent.
        case echo(MIDIMessage)
    }

    public let queue = DispatchQueue(label: "studio.evilpet.midi", qos: .userInteractive)
    private var transport: MIDITransport
    private var throttle: CCThrottle
    private var echo: EchoSuppressor
    private var stats = MIDIStatistics()
    private var flushScheduled = false
    private let clock: @Sendable () -> Double
    private var inboundHandler: (@Sendable ([Inbound]) -> Void)?
    private var outboundHandler: (@Sendable ([MIDIMessage]) -> Void)?

    /// - Parameters:
    ///   - transport: Initial transport.
    ///   - throttleInterval: Seconds between sends of the same CC.
    ///   - echoWindow: Seconds an outgoing CC can be matched as an echo.
    ///   - clock: Monotonic seconds; injectable for tests.
    public init(transport: MIDITransport, throttleInterval: Double = 0.01, echoWindow: Double = 0.3,
                clock: @escaping @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.transport = transport
        self.throttle = CCThrottle(minInterval: throttleInterval)
        self.echo = EchoSuppressor(window: echoWindow)
        self.clock = clock
        attach(transport)
    }

    public func setHandlers(inbound: @escaping @Sendable ([Inbound]) -> Void,
                            outbound: @escaping @Sendable ([MIDIMessage]) -> Void) {
        queue.async {
            self.inboundHandler = inbound
            self.outboundHandler = outbound
        }
    }

    /// Swaps the transport (CoreMIDI ↔ virtual) and clears send/echo history.
    public func setTransport(_ newTransport: MIDITransport) {
        queue.async {
            self.transport.setReceiveHandler { _ in }
            self.transport = newTransport
            self.throttle.reset()
            self.echo.reset()
            self.attach(newTransport)
        }
    }

    public func configure(throttleInterval: Double, echoWindow: Double) {
        queue.async {
            self.throttle.minInterval = max(0, throttleInterval)
            self.echo.window = max(0, echoWindow)
        }
    }

    /// Queues a CC through the throttle; the latest value is always delivered.
    public func sendCC(channel: UInt8, controller: UInt8, value: UInt8) {
        queue.async {
            let key = CCKey(channel: channel, controller: controller)
            if let value = self.throttle.submit(key, value: value, at: self.clock()) {
                self.transmit([.controlChange(channel: channel, controller: controller, value: value)])
            } else {
                self.scheduleFlush()
            }
        }
    }

    /// Sends messages immediately, bypassing the throttle (notes, program changes, panic).
    /// Sends immediately. `logged` false suppresses the monitor callback, used for MIDI Clock
    /// ticks (24 PPQN) so they do not flood the monitor.
    public func sendNow(_ messages: [MIDIMessage], logged: Bool = true) {
        queue.async { self.transmit(messages, logged: logged) }
    }

    /// Forgets that a CC was sent, so the next app value goes out even if unchanged.
    public func invalidate(channel: UInt8, controller: UInt8) {
        queue.async { self.throttle.invalidate(CCKey(channel: channel, controller: controller)) }
    }

    public func statistics() -> MIDIStatistics {
        queue.sync {
            var snapshot = stats
            snapshot.coalesced = throttle.coalescedCount
            return snapshot
        }
    }

    public func resetStatistics() {
        queue.async { self.stats = MIDIStatistics() }
    }

    /// Blocks until all work queued so far has run. For tests and orderly shutdown.
    public func waitUntilIdle() { queue.sync {} }

    // MARK: - Queue-confined

    private func attach(_ transport: MIDITransport) {
        transport.setReceiveHandler { [weak self] messages in
            guard let self else { return }
            self.queue.async { self.receive(messages) }
        }
    }

    private func transmit(_ messages: [MIDIMessage], logged: Bool = true) {
        guard !messages.isEmpty else { return }
        let now = clock()
        if transport.send(messages) {
            stats.sent += messages.count
            for case .controlChange(let channel, let controller, let value) in messages {
                echo.didSend(CCKey(channel: channel, controller: controller), value: value, at: now)
            }
            if logged { outboundHandler?(messages) }
        } else {
            stats.sendFailures += messages.count
        }
    }

    private func receive(_ messages: [MIDIMessage]) {
        let now = clock()
        var batch: [Inbound] = []
        for message in messages {
            if message == .clock {
                stats.clockTicks += 1
                continue
            }
            stats.received += 1
            if case .controlChange(let channel, let controller, let value) = message {
                let key = CCKey(channel: channel, controller: controller)
                if echo.isEcho(key, value: value, at: now) {
                    stats.echoesSuppressed += 1
                    batch.append(.echo(message))
                    continue
                }
                throttle.invalidate(key)
            }
            batch.append(.message(message))
        }
        if !batch.isEmpty { inboundHandler?(batch) }
    }

    private func scheduleFlush() {
        guard !flushScheduled else { return }
        flushScheduled = true
        queue.asyncAfter(deadline: .now() + max(throttle.minInterval, 0.001)) { [weak self] in
            guard let self else { return }
            self.flushScheduled = false
            let due = self.throttle.due(at: self.clock())
            self.transmit(due.map { .controlChange(channel: $0.key.channel, controller: $0.key.controller, value: $0.value) })
            if self.throttle.hasPending { self.scheduleFlush() }
        }
    }

    /// Records incoming-path counters that only the router can classify.
    public func count(ignoredChannel: Int = 0, unmappedCC: Int = 0) {
        queue.async {
            self.stats.ignoredChannel += ignoredChannel
            self.stats.unmappedCC += unmappedCC
        }
    }
}
