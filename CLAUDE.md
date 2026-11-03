# CLAUDE.md — EVIL PET Studio

Coding guidelines: @~/private-projects/claude-infra/global/guidelines/swift.md @~/private-projects/claude-infra/global/guidelines/hardware.md

Native macOS MIDI editor and control surface for the Endorphin.es EVIL PET granular processor; it controls the real hardware over MIDI and does not emulate its DSP. Stack: Swift, SwiftUI, CoreMIDI, DiskArbitration, Swift Testing; built with `swiftc` (no SwiftPM, no Xcode).

Team rules come from the global `CLAUDE.md`; this file only adds what is specific to this project.

## Branches

- `main` is a single empty commit. All real work is on **`worktree-phase-1`** (worktree `.claude/worktrees/phase-1`, no remote, unmerged): the INSTALLED app comes from it, plus uncommitted work in that worktree. Start from it, not from `main`.
- This docs branch only adds CLAUDE.md/README to `main`; expect to reconcile with the existing CLAUDE.md/README on `worktree-phase-1`.

## Commands (quiet variants — always use these)

| Task | Command |
|---|---|
| Tests | `./test.sh 2>&1 \| grep -E "error\|✘\|Test run"` |
| Core type check | `./build.sh --debug --core-only 2>&1 \| grep -E "error\|warning:"` |
| App build | `./build.sh 2>&1 \| grep -E "error\|warning:\|built"` |
| Build + install to /Applications | `./build.sh --install` |
| List CoreMIDI devices | `swift Tools/midi_scan.swift` |
| Raw MIDI probe | `swift Tools/midi_probe.swift listen 30` |

## Architecture (one line)

`EvilPetCore` (UI-free, tested: MIDI engine, parameter registry, controller, card + sync logic) under `EvilPetStudio` (SwiftUI views only).

## Where things live

```
Sources/EvilPetCore/    MIDI/ Parameters/ Controller/ State/ Card/ Audio/ Sync/ (README.md inside)
Sources/EvilPetStudio/  Panel/ Sidebar/ Card/ Sync/ Audio/ (views only)
Tests/EvilPetCoreTests/ Swift Testing suite
docs/                   MIDI_IMPLEMENTATION.md AUDIO_METER.md CARD_SYNC.md JUCE_INTEGRATION.md
scripts/toolchain.sh    SDK + flags shared by build.sh and test.sh
Tools/                  midi_scan.swift midi_probe.swift
```

## Conventions specific to this project

- The CC table lives only in `ParameterRegistry`; never hard-code CC numbers elsewhere.
- No MIDI feature that is not in the manual chart or verified in firmware code. Firmware-only stays `.firmwareCode` and opt-in.
- The device sends no state dump and handles no SysEx; never imply the app knows full device state.
- Card writes only through `CardFileService` (stage, never overwrite, remove `._` sidecars); never write into an `.evl`.
- Key state (PLAY/RECORD/BYPASS) has one source of truth: `KeyStateTracker`.
- Inside `#expect`, never call mutating methods: assign to a local first.

## Workflow

- No `docs/PLAN.md` yet; decisions go in `docs/` notes. Review feedback: `/resolve-review`.

## Gotchas

- SwiftPM and SwiftUI macros are broken on this CLT-only Mac: build with `build.sh` (swiftc, macOS 26.5 SDK).
- The PET is on a DOREMiDi USB-MIDI cable (ch 1), not the UCX II; the CoreMIDI entry "USB MIDI Device" is stale.
- "Doesn't respond": no THRU echo = check DIN plug direction; echo but no change = PET MENU > MIDI > RECEIVE CC is OFF (or MIDI MODE not MIDI).
- Physical PLAY/BYPASS send CC58/CC59 0/127; polarity unverified (`KeyFeedbackPolarity.isOn`). Card insertion and a real CLOUDY.WAV card sync are not hardware-verified.
- Hardware presets are `.evl` JSON + same-folder mono 24-bit/48 kHz WAV; format notes in `docs/MIDI_IMPLEMENTATION.md` and `docs/CARD_SYNC.md` (on `worktree-phase-1`).
