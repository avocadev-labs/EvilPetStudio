# EVIL PET Studio — project notes

Native macOS MIDI controller for the Endorphin.es EVIL PET. See README.md for features and
structure, and docs/MIDI_IMPLEMENTATION.md for the verified MIDI facts (manual + fw 1.63 code).

## Commands (quiet variants)

| Task | Command |
|---|---|
| Tests | `./test.sh 2>&1 \| grep -E "error\|✘\|Test run"` |
| Core type check | `./build.sh --debug --core-only 2>&1 \| grep -E "error\|warning:"` |
| App build | `./build.sh 2>&1 \| grep -E "error\|warning:\|built"` |

## Rules

- The CC table lives only in `ParameterRegistry`. Never hard-code CC numbers elsewhere.
- Never add a MIDI feature that isn't in the manual chart or verified in firmware code. Anything firmware-only stays marked `.firmwareCode` and opt-in until confirmed on hardware.
- The device sends no state dump and handles no SysEx. Never imply that the app knows the full device state.
- SwiftPM and SwiftUI macros are broken on this CLT-only Mac. Build with swiftc via `build.sh` (SDK 26.5). Inside `#expect`, never call mutating methods: assign to a local first.
- Hardware here: the EVIL PET is connected through a **DOREMiDi** USB-MIDI cable (USB 0x1a86:0x752d), not through the UCX II. It runs on channel 1 and works in both directions (verified 2026-10-28). The CoreMIDI entry "USB MIDI Device" is stale.
- Triage for "the PET doesn't respond":
  1. CoreMIDI accepts the sends but no THRU echo returns: check the DIN plug direction. The cable's OUT LED lights no matter where the plug is connected.
  2. The echo returns but nothing changes: the PET's MENU › MIDI › RECEIVE CC is OFF. It is global and persists, and THRU still echoes when it's off. Also check MIDI MODE = MIDI.
- SD card browser: never write to an `.evl`. Every card write goes through `CardFileService`, which stages the file, refuses to overwrite, and removes `._` sidecars. On FAT, even a plain new file gets one, because macOS stamps com.apple.provenance. FileManager hides `._` files, so use `CardFileService.rawNames` to see what the PET sees. Test card: `hdiutil create -size 200m -fs "MS-DOS FAT32" -volname "EVIL PET" -layout MBRSPUD x.dmg`.
