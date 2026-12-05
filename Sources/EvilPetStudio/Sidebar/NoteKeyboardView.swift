import SwiftUI
import EvilPetCore

/// A two-octave piano strip: pressing a key sends note on, releasing it sends note off.
struct NoteKeyboardView: View {
    @EnvironmentObject private var controller: StudioController

    private static let whiteSize = CGSize(width: 26, height: 84)
    private static let blackSize = CGSize(width: 16, height: 52)
    private static let gap: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                HStack(spacing: Self.gap) {
                    ForEach(NoteKeyboardLayout.whiteNotes, id: \.self) { key($0, size: Self.whiteSize, fill: .white) }
                }
                ForEach(NoteKeyboardLayout.blackKeys, id: \.note) { black in
                    key(black.note, size: Self.blackSize, fill: Theme.ink)
                        .offset(x: blackOffset(black))
                }
            }
            Text("Notes pitch the granular voice (velocity \(controller.settings.playVelocity)). C3 = note 60. PLAY starts playback.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onDisappear { controller.releaseAllNotes() }
    }

    /// Centres a black key on the seam to the right of its left-hand white key.
    private func blackOffset(_ black: NoteKeyboardLayout.BlackKey) -> CGFloat {
        CGFloat(black.leftWhiteIndex + 1) * (Self.whiteSize.width + Self.gap) - (Self.blackSize.width + Self.gap) / 2
    }

    private func key(_ note: UInt8, size: CGSize, fill: Color) -> some View {
        let held = controller.heldNotes.contains(note)
        return RoundedRectangle(cornerRadius: 3)
            .fill(held ? Theme.ledBlue : fill)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.ink.opacity(0.5), lineWidth: 1))
            .frame(width: size.width, height: size.height)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in controller.noteOn(note) }
                .onEnded { _ in controller.noteOff(note) })
            .help(NoteKeyboardLayout.name(note))
            .accessibilityLabel("Note \(NoteKeyboardLayout.name(note))")
    }
}
