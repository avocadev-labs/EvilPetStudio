# EVIL PET Studio

A native macOS MIDI editor and control surface for the Endorphin.es EVIL PET granular processor.
It controls the real hardware over MIDI and does not emulate its DSP.

Status: Phase 1 is built (panel, control surface, favorites, capability matrix, MIDI monitor,
setup/diagnostics, SD card browser, CLOUDY.WAV card sync). The work lives on branch
`worktree-phase-1`; `main` is an empty root commit. Hardware round trip is not fully confirmed.

## Build, test, install

```sh
./build.sh                        # builds build/EVIL PET Studio.app
./build.sh --install              # also copies it to /Applications
./build.sh --debug --core-only    # type-check EvilPetCore only
./test.sh                         # Swift Testing suite
```

`build.sh` calls `swiftc` directly because SwiftPM is broken on Command Line Tools-only Macs;
`Package.swift` is for opening the project in Xcode.

## Requirements

- macOS on Apple Silicon, Command Line Tools with the macOS 26.5 SDK (no Xcode needed).
- An EVIL PET connected through a USB-MIDI cable (DIN MIDI only on the device), MIDI RECEIVE CC on.
