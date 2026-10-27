# EVIL PET Studio

A native macOS MIDI editor and control surface for the Endorphin.es **EVIL PET** granular
processor. It is built with Swift, SwiftUI and CoreMIDI, and runs offline on Apple Silicon.
It controls the real hardware over MIDI and does not emulate its DSP.

## Pages

- **Panel**: an interactive copy of the front panel. Knobs edit the primary or the SHIFT layer, and each knob shows both values.
  - RECORD sends CC69.
  - PLAY sends note 60.
  - The encoder sends Program Change.
  - LFO SELECT picks which LFO the LFO knob addresses.
  - Keys with no MIDI command are disabled and say why.
- **Control Surface**: every MIDI parameter in sections, always visible: Grains, Saturation, Filter, ADSR, Reverb, Overtone, LFO 1–3, Performance and Undocumented.
  - Primary and SHIFT controls sit side by side.
  - Types are dropdowns showing their verified CC ranges.
- **Favorites**: controls pinned with ☆, reorderable, persisted.
- **Capabilities**: every hardware menu setting, classified as *Direct MIDI*, *Software-side* or *Hardware only*.
- **MIDI Monitor**: OUT, IN, ECHO (THRU copies, dropped) and SKIP lines.
- **Setup & Diagnostics**:
  - ports, channel and Identify;
  - CC49 position test, send-all and panic;
  - throttle and echo window;
  - counters;
  - a virtual EVIL PET for working without hardware.

## Commands

| Task | Command |
|---|---|
| Build the app (release) | `./build.sh` → `build/EVIL PET Studio.app` |
| Build and install to /Applications | `./build.sh --install` |
| Type-check the core only | `./build.sh --debug --core-only` |
| Run the tests | `./test.sh` |
| List CoreMIDI devices | `swift Tools/midi_scan.swift` |
| Raw MIDI probe | `swift Tools/midi_probe.swift listen 30` / `send <destID> <ch> <cc> <v…>` |

`build.sh` calls `swiftc` directly because SwiftPM is broken on Command Line Tools-only Macs.
Open `Package.swift` in Xcode for IDE work.

## Structure

- `Sources/EvilPetCore`: UI-free and testable. See its README.
- `Sources/EvilPetStudio`: SwiftUI views only. `Panel/` holds the hardware panel, `Sidebar/` the other pages.
- `Tests/EvilPetCoreTests`: Swift Testing suite.
- `docs/MIDI_IMPLEMENTATION.md`: verified MIDI facts, from the manual and the firmware code.
- `docs/reference-panel.jpg`: the visual reference.

## Connecting the hardware

The EVIL PET has DIN MIDI only, so it reaches the Mac through a USB-MIDI cable or interface,
and the port carries the cable's name, not "EVIL PET".

- On first launch the app selects the only online MIDI adapter, if there is exactly one.
- Otherwise, click **Identify** and turn any knob on the PET. That selects the cable's IN and OUT and the channel.
- Saved ports reconnect automatically when they reappear.
