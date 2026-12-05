import Foundation

/// Geometry of the on-screen keyboard: which notes it shows and where the black keys sit.
public enum NoteKeyboardLayout {
    /// Two octaves centred on PLAY's note 60 (C3 in the manual's naming).
    public static let range: ClosedRange<UInt8> = 48...72

    /// A black key and the index of the white key on its left.
    public struct BlackKey: Equatable, Sendable {
        public let note: UInt8
        public let leftWhiteIndex: Int
    }

    private static let blackPitchClasses: Set<UInt8> = [1, 3, 6, 8, 10]
    private static let pitchNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    public static func isBlack(_ note: UInt8) -> Bool { blackPitchClasses.contains(note % 12) }

    public static let whiteNotes: [UInt8] = range.filter { !isBlack($0) }

    public static let blackKeys: [BlackKey] = range.filter(isBlack).compactMap { note in
        whiteNotes.firstIndex(of: note - 1).map { BlackKey(note: note, leftWhiteIndex: $0) }
    }

    /// Note name in the manual's octave numbering, where note 60 is C3.
    public static func name(_ note: UInt8) -> String {
        "\(pitchNames[Int(note % 12)])\(Int(note) / 12 - 2)"
    }
}
