@testable import EvilPetCore
import Foundation
import Testing

/// Level measurement, the audio→UI ring and meter ballistics.
struct AudioMeterTests {
    private func block(_ samples: [Float], right: [Float]? = nil) -> LevelBlock {
        samples.withUnsafeBufferPointer { l in
            guard let right else { return LevelAnalyzer.analyze(left: l.baseAddress!, right: nil, frames: l.count) }
            return right.withUnsafeBufferPointer { LevelAnalyzer.analyze(left: l.baseAddress!, right: $0.baseAddress!, frames: l.count) }
        }
    }

    private func sine(amplitude: Float, frames: Int = 4800) -> [Float] {
        (0..<frames).map { amplitude * sin(2 * .pi * 1000 * Float($0) / 48000) }
    }

    // MARK: Analyzer

    @Test func analyzerMeasuresPeakAndSquaresPerChannel() {
        let measured = block([0.1, -0.5, 0.25], right: [0, 0, 0.2])
        #expect(measured.peak.left == 0.5)
        #expect(measured.peak.right == 0.2)
        #expect(abs(measured.sumOfSquares.left - 0.3225) < 1e-6)
        #expect(measured.frames == 3)
        #expect(measured.clipped == (false, false))
    }

    @Test func monoSourceFeedsBothChannels() {
        let measured = block([0.3, -0.6])
        #expect(measured.peak.left == measured.peak.right)
        #expect(measured.sumOfSquares.left == measured.sumOfSquares.right)
    }

    @Test func fullScaleSampleFlagsClipOnThatChannelOnly() {
        let measured = block([0.2, -1.0], right: [0.2, 0.9])
        #expect(measured.clipped == (true, false))
    }

    // MARK: Ring

    @Test func ringDrainsEverythingPushedMergedIntoOne() {
        let ring = LevelBlockRing(capacity: 4)
        ring.push(block([0.2, 0.2]))
        ring.push(block([0.7, 0.1]))
        let merged = ring.drain()
        #expect(merged?.peak.left == 0.7)
        #expect(merged?.frames == 4)
        #expect(ring.drain() == nil)
    }

    @Test func fullRingDropsNewBlocksAndCountsThem() {
        let ring = LevelBlockRing(capacity: 2)
        #expect(ring.push(block([0.1])))
        #expect(ring.push(block([0.2])))
        #expect(!ring.push(block([0.9])))
        #expect(ring.dropped == 1)
        #expect(ring.drain()?.peak.left == 0.2)
        #expect(ring.push(block([0.3])))
    }

    @Test func ringSurvivesConcurrentProducerAndConsumer() async {
        let ring = LevelBlockRing(capacity: 8)
        let one = block([0.5])
        let producer = Task.detached { for _ in 0..<20_000 { ring.push(one) } }
        var frames = 0
        while frames + ring.dropped < 20_000 {
            if let merged = ring.drain() { frames += merged.frames } else { await Task.yield() }
        }
        await producer.value
        frames += ring.drain()?.frames ?? 0
        #expect(frames + ring.dropped == 20_000)
    }

    // MARK: Ballistics

    @Test func peakBarJumpsUpAndFallsAtTheReleaseRate() {
        var meter = ChannelMeter()
        let ballistics = MeterBallistics()
        let up = meter.step(peak: 0.5, meanSquare: 0.1, clipped: false, elapsed: 1.0 / 30, ballistics: ballistics)
        #expect(abs(up.levelDB - -6.0206) < 0.01)
        let down = meter.step(peak: 0, meanSquare: 0, clipped: false, elapsed: 0.3, ballistics: ballistics)
        #expect(abs(down.levelDB - (-6.0206 - 4)) < 0.01)  // 20 dB / 1.5 s × 0.3 s
    }

    @Test func rmsOfASineSettlesThreeDecibelsUnderItsPeak() {
        let sineBlock = block(sine(amplitude: 0.5))
        var meter = StereoMeter()
        var reading = StereoReading()
        for _ in 0..<60 { reading = meter.step(sineBlock, elapsed: 0.1, ballistics: MeterBallistics(measurement: .rms)) }
        #expect(abs(reading.left.levelDB - (-6.0206 - 3.0103)) < 0.05)
        #expect(abs(reading.left.peakHoldDB - -6.0206) < 0.05)
    }

    @Test func vuBallisticsReachNearlyFullReadingAfterIntegrationTime() {
        var meter = ChannelMeter()
        let vu = MeterBallistics(measurement: .peak, vuBallistics: true)
        var reading = ChannelReading()
        let first = meter.step(peak: 1, meanSquare: 0.5, clipped: false, elapsed: 0.01, ballistics: vu)
        for _ in 0..<29 { reading = meter.step(peak: 1, meanSquare: 0.5, clipped: false, elapsed: 0.01, ballistics: vu) }
        #expect(first.levelDB < -6)  // no instant jump
        #expect(reading.levelDB > -0.2)  // ~99 % of the way after 300 ms
    }

    @Test func peakHoldWaitsThenFalls() {
        var meter = ChannelMeter()
        let ballistics = MeterBallistics()
        _ = meter.step(peak: 1, meanSquare: 0, clipped: false, elapsed: 0.01, ballistics: ballistics)
        let held = meter.step(peak: 0, meanSquare: 0, clipped: false, elapsed: 1.4, ballistics: ballistics)
        #expect(held.peakHoldDB == 0)
        let falling = meter.step(peak: 0, meanSquare: 0, clipped: false, elapsed: 0.3, ballistics: ballistics)
        #expect(falling.peakHoldDB < 0)
    }

    @Test func clipWarningLastsTwoSeconds() {
        var meter = ChannelMeter()
        let ballistics = MeterBallistics()
        #expect(meter.step(peak: 1, meanSquare: 1, clipped: true, elapsed: 0.01, ballistics: ballistics).clipping)
        #expect(meter.step(peak: 0, meanSquare: 0, clipped: false, elapsed: 1.9, ballistics: ballistics).clipping)
        #expect(!meter.step(peak: 0, meanSquare: 0, clipped: false, elapsed: 0.2, ballistics: ballistics).clipping)
    }

    @Test func silenceReadsMinusInfinityNotAFakeLevel() {
        var meter = StereoMeter()
        let reading = meter.step(nil, elapsed: 0.1, ballistics: MeterBallistics())
        #expect(reading.active)
        #expect(reading.left.levelDB == -.infinity)
        #expect(MeterScale.pixels(reading.left.levelDB, width: 120) == 0)
        #expect(!StereoReading.inactive.active)
    }

    // MARK: Scale

    @Test func iecScaleEndpointsAndKnownPoints() {
        #expect(MeterScale.deflection(0) == 1)
        #expect(MeterScale.deflection(6) == 1)
        #expect(MeterScale.deflection(-.infinity) == 0)
        #expect(MeterScale.deflection(-20) == 0.5)
        #expect(MeterScale.deflection(-70) == 0)
        #expect(MeterScale.pixels(-20, width: 120) == 60)
    }

    @Test func iecScaleIsMonotonic() {
        let points = stride(from: -80.0, through: 0, by: 0.5).map(MeterScale.deflection)
        #expect(zip(points, points.dropFirst()).allSatisfy { $0 <= $1 })
    }
}
