import Foundation

/// What the meter bar shows. The peak-hold marker always shows the true sample peak.
public enum MeterMeasurement: String, CaseIterable, Codable, Sendable {
    case peak, rms

    public var label: String { self == .peak ? "Peak" : "RMS" }
}

/// Meter timing. Defaults follow common practice: PPM-style fall of 20 dB in 1.5 s, a 300 ms RMS
/// window, a 300 ms VU integration time (IEC 60268-17), peak hold 1.5 s, clip warning 2 s.
public struct MeterBallistics: Equatable, Sendable {
    public var measurement: MeterMeasurement
    /// VU-style ballistics: the bar rises and falls with a 300 ms integration time instead of
    /// jumping to the peak and falling at `releaseDBPerSecond`.
    public var vuBallistics: Bool
    public var releaseDBPerSecond: Double = 20 / 1.5
    public var rmsWindow: TimeInterval = 0.3
    public var vuIntegrationTime: TimeInterval = 0.3
    public var peakHoldTime: TimeInterval = 1.5
    public var clipHoldTime: TimeInterval = 2
    /// Anything below reads as silence (−∞).
    public var floorDB: Double = -70

    public init(measurement: MeterMeasurement = .peak, vuBallistics: Bool = false) {
        self.measurement = measurement
        self.vuBallistics = vuBallistics
    }
}

/// One channel's displayed level, peak hold and clip warning.
public struct ChannelReading: Equatable, Sendable {
    /// Bar level in dBFS (`-infinity` = silence).
    public var levelDB: Double = -.infinity
    /// Held sample peak in dBFS.
    public var peakHoldDB: Double = -.infinity
    /// A clip happened within the last `clipHoldTime`.
    public var clipping = false

    public init(levelDB: Double = -.infinity, peakHoldDB: Double = -.infinity, clipping: Bool = false) {
        self.levelDB = levelDB
        self.peakHoldDB = peakHoldDB
        self.clipping = clipping
    }
}

/// What the OLED strip draws. `active == false` = no live input: draw empty, inactive meters.
public struct StereoReading: Equatable, Sendable {
    public var left = ChannelReading()
    public var right = ChannelReading()
    public var active = false

    public init(left: ChannelReading = ChannelReading(), right: ChannelReading = ChannelReading(), active: Bool = false) {
        self.left = left
        self.right = right
        self.active = active
    }

    public static let inactive = StereoReading()
}

/// Ballistics state for one channel. Pure and clock-free: the caller passes elapsed time, so the
/// same code runs at any UI rate and is deterministic under test.
public struct ChannelMeter: Sendable {
    private var barDB = -Double.infinity
    private var meanSquare = 0.0
    /// Two cascaded one-pole stages on linear amplitude ≈ the damped VU needle.
    private var vuStage = (0.0, 0.0)
    private var holdDB = -Double.infinity
    private var holdAge: TimeInterval = 0
    private var clipAge: TimeInterval = .infinity

    public init() {}

    /// Advances by `elapsed` seconds with the audio measured during that time.
    /// - Parameter peak: the largest absolute sample (linear); 0 when no audio arrived.
    /// - Parameter meanSquare: mean of squared samples over the period; 0 when no audio arrived.
    /// - Parameter clipped: a sample reached the clip threshold.
    /// - Parameter elapsed: seconds since the previous step.
    /// - Parameter ballistics: timing and measurement settings.
    /// - Returns: the reading to display.
    public mutating func step(peak: Float, meanSquare blockMeanSquare: Double, clipped: Bool,
                              elapsed: TimeInterval, ballistics: MeterBallistics) -> ChannelReading {
        let dt = max(0, elapsed)
        let peakDB = Self.decibels(Double(peak), floor: ballistics.floorDB)

        meanSquare += (blockMeanSquare - meanSquare) * Self.smoothing(dt, ballistics.rmsWindow)
        let rmsDB = Self.decibels(meanSquare.squareRoot(), floor: ballistics.floorDB)
        let target = ballistics.measurement == .peak ? peakDB : rmsDB

        if ballistics.vuBallistics {
            // Each stage reaches 99 % in ~6.6 τ; two stages land the 300 ms integration time.
            let alpha = Self.smoothing(dt, ballistics.vuIntegrationTime / 6.6)
            let linear = target.isFinite ? pow(10, target / 20) : 0
            vuStage.0 += (linear - vuStage.0) * alpha
            vuStage.1 += (vuStage.0 - vuStage.1) * alpha
            barDB = Self.decibels(vuStage.1, floor: ballistics.floorDB)
        } else {
            let fallen = barDB - ballistics.releaseDBPerSecond * dt
            barDB = Self.atFloor(max(target, fallen), ballistics.floorDB)
        }

        if peakDB >= holdDB {
            holdDB = peakDB
            holdAge = 0
        } else {
            holdAge += dt
            if holdAge > ballistics.peakHoldTime {
                holdDB = Self.atFloor(max(peakDB, holdDB - ballistics.releaseDBPerSecond * dt), ballistics.floorDB)
            }
        }

        clipAge = clipped ? 0 : clipAge + dt
        return ChannelReading(levelDB: barDB, peakHoldDB: holdDB, clipping: clipAge <= ballistics.clipHoldTime)
    }

    /// dBFS of a linear amplitude; `-infinity` at or below `floor`.
    public static func decibels(_ linear: Double, floor: Double) -> Double {
        guard linear > 0 else { return -.infinity }
        return atFloor(20 * log10(linear), floor)
    }

    private static func atFloor(_ db: Double, _ floor: Double) -> Double { db <= floor ? -.infinity : db }

    /// One-pole coefficient for `dt` seconds with time constant `tau`.
    private static func smoothing(_ dt: TimeInterval, _ tau: TimeInterval) -> Double {
        tau > 0 ? 1 - exp(-dt / tau) : 1
    }
}

/// Left + right ballistics fed from merged `LevelBlock`s.
public struct StereoMeter: Sendable {
    private var left = ChannelMeter()
    private var right = ChannelMeter()

    public init() {}

    /// - Parameter block: everything measured since the previous step, or nil when nothing arrived.
    /// - Parameter elapsed: seconds since the previous step.
    /// - Parameter ballistics: timing and measurement settings.
    /// - Returns: an active reading.
    public mutating func step(_ block: LevelBlock?, elapsed: TimeInterval, ballistics: MeterBallistics) -> StereoReading {
        let block = block ?? LevelBlock()
        let frames = Double(max(block.frames, 1))
        let l = left.step(peak: block.peak.left, meanSquare: block.sumOfSquares.left / frames,
                          clipped: block.clipped.left, elapsed: elapsed, ballistics: ballistics)
        let r = right.step(peak: block.peak.right, meanSquare: block.sumOfSquares.right / frames,
                           clipped: block.clipped.right, elapsed: elapsed, ballistics: ballistics)
        return StereoReading(left: l, right: r, active: true)
    }
}
