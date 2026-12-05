# EVIL PET Studio

A native macOS MIDI editor and control surface for the Endorphin.es **EVIL PET** granular
processor. It is built with Swift, SwiftUI and CoreMIDI, and runs offline on Apple Silicon.
It controls the real hardware over MIDI and does not emulate its DSP.

## Pages

- **Panel**: an interactive copy of the front panel. Knobs edit the primary or the SHIFT layer, and each knob shows both values.
  - The OLED's bottom strip shows real-time L/R input levels from a selectable Core Audio input (peak/RMS, optional VU ballistics, peak hold, clip warning). Right-click the OLED to pick the input or hide the meters. See `docs/AUDIO_METER.md`.
  - RECORD sends CC69.
  - PLAY sends note 60.
  - The encoder sends Program Change.
  - LFO SELECT picks which LFO the LFO knob addresses.
  - Keys with no MIDI command are disabled and say why.
- **Control Surface**: every MIDI parameter in sections, always visible: Grains, Saturation, Filter, ADSR, Reverb, Overtone, LFO 1–3, Performance and Undocumented. A two-octave **Keyboard** on top sends note on / off (C2–C4, PLAY velocity) to pitch the granular voice.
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

## SD card Sample Browser

Click the microSD slot on the panel (or **Device › EVIL PET Card…**, ⌥⌘K) to open it. A volume
named EVILPET in any case or spacing ("Evil Pet", "EVIL_PET") is associated automatically.

- Lists folders, presets and WAVs. Search covers the whole card; sort by name, type, size, length or date.
- **WAVs**: the PET's waveform screen, format, a check against the manual's LOAD WAV rules
  (PCM 16/24-bit, 44.1/48/96 kHz, stereo summed, 10-minute buffer), the presets that load the WAV, and Play on the Mac.
- **Presets (.evl)** are read-only: the WAV they reference (same folder, bare name), modes, the 27 knob values, LFOs.
- Drop WAVs from Finder to copy them. The **48K** toggle converts on import to 48 kHz 24-bit mono; Mac originals are never changed. **48K COPY** writes `NAME_48K.wav` next to a card file.
- Writes go through a hidden temporary file and never replace an existing name. The `._` sidecars macOS adds on FAT/exFAT are removed, and **CLEAN** sweeps old ones.
- Renaming or moving a preset, a WAV that presets load, or a folder with presets asks first. Preset contents are never edited.
- Shows capacity and free space, with **Finder** and **Eject** buttons. Insertion, removal and Finder changes refresh the list live.

Copying puts files on the card only. The PET sees them once the card is back in it and they are loaded there (LOAD PRESET / LOAD WAV).

## Commands

| Task | Command |
|---|---|
| Build the app (release) | `./build.sh` → `build/EVIL PET Studio.app` |
| Build and install to /Applications | `./build.sh --install` |
| Type-check the core only | `./build.sh --debug --core-only` |
| Run the tests | `./test.sh` |
| List CoreMIDI devices | `swift Tools/midi_scan.swift` |
| Raw MIDI probe | `swift Tools/midi_probe.swift listen 30` / `send <destID> <ch> <cc> <v…>` |
| Build + install the VST3, run its tests | `plugin/build.sh --test` |
| Check the plug-in link (no hardware) | `./build.sh && scripts/e2e_link.sh` |
| Build a shareable installer (app + VST3, universal) | `scripts/package_release.sh` → `dist/EVIL-PET-Studio-<version>.pkg` |

`build.sh` calls `swiftc` directly because SwiftPM is broken on Command Line Tools-only Macs.
Open `Package.swift` in Xcode for IDE work.

## Structure

- `Sources/EvilPetCore`: UI-free and testable. See its README.
- `Sources/EvilPetStudio`: SwiftUI views only. `Panel/` holds the hardware panel, `Sidebar/` the other pages, `Card/` the SD card browser, `Audio/` the Core Audio input for the OLED meters.
- `Sources/EvilPetCore/Card`: WAV parsing, EVIL PET compatibility, read-only .evl summary, card index, naming, safe file writes.
- `Tests/EvilPetCoreTests`: Swift Testing suite.
- `docs/MIDI_IMPLEMENTATION.md`: verified MIDI facts, from the manual and the firmware code.
- `docs/AUDIO_METER.md`: the OLED level meter: pipeline, real-time rules, spec shared with the future plug-in.
- `docs/reference-panel.jpg`: the visual reference.
- `Sources/*/Link`: EVIL PET Link, the localhost OSC server the VST3 talks to. See `docs/EVIL_PET_LINK.md`.
- `plugin/`: the **Evil Pet Studio VST3** (JUCE/CMake, built separately). Linked to this app it is a remote copy of the Panel tab: same values, LEDs and OLED, and every gesture or host automation runs through the app. See `plugin/README.md`.

## Connecting the hardware

The EVIL PET has DIN MIDI only, so it reaches the Mac through a USB-MIDI cable or interface,
and the port carries the cable's name, not "EVIL PET".

- On first launch the app selects the only online MIDI adapter, if there is exactly one.
- Otherwise, click **Identify** and turn any knob on the PET. That selects the cable's IN and OUT and the channel.
- Saved ports reconnect automatically when they reappear.
