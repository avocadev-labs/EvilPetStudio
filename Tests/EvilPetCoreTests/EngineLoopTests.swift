@testable import EvilPetCore
import Foundation
import Testing

/// Collects engine callbacks across threads.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var inboundStore: [MIDIEngine.Inbound] = []
    private var outboundStore: [MIDIMessage] = []

    var inbound: [MIDIEngine.Inbound] { lock.withLock { inboundStore } }
    var outbound: [MIDIMessage] { lock.withLock { outboundStore } }

    func record(inbound batch: [MIDIEngine.Inbound]) { lock.withLock { inboundStore += batch } }
    func record(outbound batch: [MIDIMessage]) { lock.withLock { outboundStore += batch } }
}

/// End-to-end loop prevention: engine ↔ virtual EVIL PET with MIDI THRU on.
struct EngineLoopTests {
    private func makeEngine(throttle: Double = 0) -> (MIDIEngine, VirtualEvilPet, Recorder) {
        let device = VirtualEvilPet()
        try? device.connectInput(VirtualEvilPet.sourceID)
        try? device.selectOutput(VirtualEvilPet.destinationID)
        let engine = MIDIEngine(transport: device, throttleInterval: throttle, echoWindow: 0.5)
        let recorder = Recorder()
        engine.setHandlers(inbound: { recorder.record(inbound: $0) }, outbound: { recorder.record(outbound: $0) })
        engine.waitUntilIdle()
        return (engine, device, recorder)
    }

    @Test func thruEchoIsClassifiedAndNeverResent() {
        let (engine, device, recorder) = makeEngine()
        engine.sendCC(channel: 0, controller: 49, value: 64)
        engine.waitUntilIdle()
        engine.waitUntilIdle()
        #expect(device.value(forCC: 49) == 64)
        #expect(recorder.inbound == [.echo(.controlChange(channel: 0, controller: 49, value: 64))])
        #expect(recorder.outbound.count == 1)
        let stats = engine.statistics()
        #expect(stats.sent == 1 && stats.echoesSuppressed == 1)
    }

    @Test func hardwareKnobMoveIsDeliveredAsMessage() {
        let (engine, device, recorder) = makeEngine()
        device.turnKnob(.size, to: 100)
        engine.waitUntilIdle()
        #expect(recorder.inbound == [.message(.controlChange(channel: 0, controller: 50, value: 100))])
        #expect(engine.statistics().sent == 0)
    }

    @Test func knobMoveToTheValueTheAppLastSentIsNotMistakenForEchoAfterWindow() {
        let device = VirtualEvilPet()
        try? device.connectInput(VirtualEvilPet.sourceID)
        try? device.selectOutput(VirtualEvilPet.destinationID)
        device.thruEnabled = false
        let now = Clock()
        let engine = MIDIEngine(transport: device, throttleInterval: 0, echoWindow: 0.3, clock: { now.value })
        let recorder = Recorder()
        engine.setHandlers(inbound: { recorder.record(inbound: $0) }, outbound: { _ in })
        engine.sendCC(channel: 0, controller: 49, value: 30)
        engine.waitUntilIdle()
        now.value = 5
        device.turnKnob(.position, to: 30)
        engine.waitUntilIdle()
        #expect(recorder.inbound == [.message(.controlChange(channel: 0, controller: 49, value: 30))])
    }

    @Test func throttledBurstDeliversFinalValue() async throws {
        let (engine, device, recorder) = makeEngine(throttle: 0.02)
        for value in 0...50 { engine.sendCC(channel: 0, controller: 70, value: UInt8(value)) }
        try await Task.sleep(nanoseconds: 120_000_000)
        engine.waitUntilIdle()
        #expect(device.value(forCC: 70) == 50)
        #expect(recorder.outbound.count < 10)
        #expect(engine.statistics().coalesced > 0)
    }

    @Test func noOutputMeansSendFailureNotCrash() {
        let device = VirtualEvilPet()
        let engine = MIDIEngine(transport: device, throttleInterval: 0, echoWindow: 0.3)
        engine.sendCC(channel: 0, controller: 49, value: 1)
        engine.waitUntilIdle()
        #expect(engine.statistics().sendFailures == 1)
    }
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0.0
    var value: Double {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }
}
