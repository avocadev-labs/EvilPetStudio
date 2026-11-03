# JUCE integration path (future)

EVIL PET Studio is a native Swift/SwiftUI/CoreMIDI app. Nothing here depends on JUCE, and the
Swift build (`build.sh`) is unchanged. This note records how a future JUCE plug-in could reuse
this project without disturbing it.

- **Toolchain (verified 2026-10-28):** JUCE 9.0.4 at `~/Developer/JUCE`; CMake 4, Ninja, Apple
  clang, `auval`. A minimal AU+VST3 test plug-in builds and `auval` passes — see `~/github/JucePluginTest`.
- **What to share, not duplicate:** the MIDI facts (CC map, enum bands, provenance) in
  `Sources/EvilPetCore/Parameters/*` are the single source of truth. A JUCE plug-in should consume
  the same data (e.g. exported as JSON) rather than re-encoding CC numbers.
- **Suggested shape:** add a sibling `plugin/` CMake project (JUCE `juce_add_plugin`, FORMATS AU
  VST3) that links a thin C++ port of the parameter registry, or reads a generated table. Keep it a
  separate target so the Swift app and the plug-in build independently.
- **Boundary:** do not add JUCE or CMake to the Swift app target; keep `EvilPetCore`/`EvilPetStudio`
  pure Swift.
- **OLED level meter:** the plug-in editor reuses the meter spec in `docs/AUDIO_METER.md` (same pixel
  rows, scale and ballistics), fed from the plug-in's input bus through a lock-free FIFO.
