import Accelerate

/// Level summary of one audio block for one stereo pair: what the audio thread hands to the UI.
/// Plain values only, so it can be copied into the lock-free `LevelBlockRing` without allocating.
public struct LevelBlock: Equatable, Sendable {
    /// Absolute sample peak per channel (linear, 1.0 = 0 dBFS).
    public var peak: (left: Float, right: Float)
    /// Sum of squared samples per channel, for RMS over any number of blocks.
    public var sumOfSquares: (left: Double, right: Double)
    public var frames: Int
    /// A sample at or above `LevelAnalyzer.clipThreshold` occurred on that channel.
    public var clipped: (left: Bool, right: Bool)

    public init(peak: (Float, Float) = (0, 0), sumOfSquares: (Double, Double) = (0, 0), frames: Int = 0,
                clipped: (Bool, Bool) = (false, false)) {
        self.peak = (peak.0, peak.1)
        self.sumOfSquares = (sumOfSquares.0, sumOfSquares.1)
        self.frames = frames
        self.clipped = (clipped.0, clipped.1)
    }

    /// Combines blocks that arrived between two UI ticks into one.
    public mutating func merge(_ other: LevelBlock) {
        peak = (max(peak.left, other.peak.left), max(peak.right, other.peak.right))
        sumOfSquares = (sumOfSquares.left + other.sumOfSquares.left, sumOfSquares.right + other.sumOfSquares.right)
        frames += other.frames
        clipped = (clipped.left || other.clipped.left, clipped.right || other.clipped.right)
    }

    public static func == (a: LevelBlock, b: LevelBlock) -> Bool {
        a.peak == b.peak && a.sumOfSquares == b.sumOfSquares && a.frames == b.frames && a.clipped == b.clipped
    }
}

/// Measures a block of non-interleaved Float32 audio. Real-time safe: vDSP only, no allocation,
/// no locks, so it is called directly from a Core Audio input callback or a plug-in's process call.
public enum LevelAnalyzer {
    /// −0.01 dBFS: a converter at full scale reads 1.0, float rounding can leave it a hair below.
    public static let clipThreshold: Float = 0.99885

    /// - Parameter left: the left (or only) channel's samples.
    /// - Parameter right: the right channel's samples; `nil` for a mono source (L is copied to R).
    /// - Parameter frames: number of samples per channel.
    /// - Returns: the block's peak, sum of squares and clip flags.
    public static func analyze(left: UnsafePointer<Float>, right: UnsafePointer<Float>?, frames: Int) -> LevelBlock {
        guard frames > 0 else { return LevelBlock() }
        let l = measure(left, frames)
        let r = right.map { measure($0, frames) } ?? l
        return LevelBlock(peak: (l.peak, r.peak), sumOfSquares: (l.squares, r.squares), frames: frames,
                          clipped: (l.peak >= clipThreshold, r.peak >= clipThreshold))
    }

    private static func measure(_ samples: UnsafePointer<Float>, _ frames: Int) -> (peak: Float, squares: Double) {
        var peak: Float = 0
        var squares: Float = 0
        vDSP_maxmgv(samples, 1, &peak, vDSP_Length(frames))
        vDSP_svesq(samples, 1, &squares, vDSP_Length(frames))
        return (peak.isFinite ? peak : 0, squares.isFinite ? Double(squares) : 0)
    }
}
