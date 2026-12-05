/// Maps dBFS to bar deflection with the IEC 60268-18 meter scale: more resolution near the top,
/// where levels matter, and −60 dB still visible. Shared by every meter view (OLED strip, plug-in).
public enum MeterScale {
    /// Deflection in 0…1 for `db` dBFS (0 dBFS = 1, at or below −70 dB = 0).
    public static func deflection(_ db: Double) -> Double {
        guard db.isFinite else { return db > 0 ? 1 : 0 }
        let percent: Double
        switch db {
        case ..<(-70): percent = 0
        case ..<(-60): percent = (db + 70) * 0.25
        case ..<(-50): percent = (db + 60) * 0.5 + 2.5
        case ..<(-40): percent = (db + 50) * 0.75 + 7.5
        case ..<(-30): percent = (db + 40) * 1.5 + 15
        case ..<(-20): percent = (db + 30) * 2 + 30
        default: percent = (db + 20) * 2.5 + 50
        }
        return min(max(percent / 100, 0), 1)
    }

    /// Whole pixels of a `width`-pixel bar lit for `db` dBFS.
    public static func pixels(_ db: Double, width: Int) -> Int {
        Int((deflection(db) * Double(width)).rounded())
    }
}
