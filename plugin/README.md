# Evil Pet Studio VST3

The EVIL PET front panel as a VST3 (Apple Silicon, JUCE). With **EVIL PET Studio** running it is a
second view of the app's Panel tab: the same coral panel, values, LEDs, key states and OLED pixels,
and every knob, key, function key, encoder move or host automation runs through the app. The app
keeps the only MIDI connection to the PET. Protocol: `docs/EVIL_PET_LINK.md`.

## In Ableton Live

1. `plugin/build.sh` builds and installs `~/Library/Audio/Plug-Ins/VST3/Evil Pet Studio.vst3`.
   Rescan plug-ins in Live (VST3 system folders on).
2. Put **Evil Pet Studio** on an audio track and open EVIL PET Studio (the bar's **Open EVIL PET
   Studio** launches it). The bar turns green: **LINKED TO EVIL PET Studio**.
3. Turn knobs in either window: both follow. Use Live's **Configure** to expose parameters for
   automation; automation goes through the app to the PET.
4. Opening a set sends nothing. Linked, the panel shows the app's state; **Recall set values** sends
   the values saved in the set (performance toggles excluded).
5. **AUDIO IN** brings the PET's sound into the track, like Overbridge (see below).

Without the app the bar offers a MIDI output and channel and the plug-in sends CCs itself, with
plain values and no function keys, as in 0.1.0. Don't pick the PET's port there while the app runs.

## Audio in (Overbridge-style)

The PET has no USB audio, so the plug-in reads the interface input the PET is cabled to (on this
studio: Fireface UCX II **Analog 7 + 8**, TotalMix IN7 "EVIL PET") and outputs it on the track.

- Pick the input in the **AUDIO IN** row. Off = the track's own input passes through. A new
  instance starts on the last input picked; the choice is saved in the set.
- The light is green with signal, dim green while capturing silence, grey when off.
- It never changes the interface's rate or buffer size; it resamples into Live's rate and reports
  its latency (≈ 24 ms at 44.1 kHz / 512) so Live compensates it.
- **Recording:** Live records a track's *input*, not its devices' output. Put the plug-in on an
  audio track (Monitor **In**), then record on a second audio track with Audio From = that track,
  **Post FX**. Mute the PET's input in TotalMix's main mix if you hear it twice.

`CaptureCheck` (built with the plug-in) tests an input without Live: no arguments lists inputs as
`uid|first|count`; `CaptureCheck <uid> <first> <count> [seconds]` captures and reports level,
underruns and whether the device's settings moved.

## Build and checks

| Task | Command |
|---|---|
| Build + install, build the tests | `plugin/build.sh` |
| … and run the tests | `plugin/build.sh --test` |
| Render the panel to PNG | `plugin/build/PanelSnapshot_artefacts/Release/PanelSnapshot <dir>` |
| Link end-to-end (virtual PET) | `./build.sh && scripts/e2e_link.sh` (runs `LinkCheck` too) |
| Capture a real input (read-only) | `plugin/build/CaptureCheck_artefacts/Release/CaptureCheck` |
| Regenerate the CC table | `python3 plugin/tools/generate_registry.py` |

JUCE comes from `~/Developer/JUCE` (pass `-DJUCE_DIR=` to override). JUCE is separately licensed;
see `JUCE-LICENSE.md` before distributing builds.

## Structure

- `Source/Registry/`: the CC table, generated from `ParameterRegistry.swift`. Parameter ids are
  frozen: Live sets store them.
- `Source/Model/`: `PanelModel` (what the panel draws), `PanelActions` (what it can ask for),
  `PanelLayout` (the knob table, as in `PanelLayout.swift`).
- `Source/Link/`: EVIL PET Link client: protocol constants, message decoding, subscription.
- `Source/Audio/`: audio-in capture: `CoreAudioInput` (HAL IOProc, no JUCE device layer),
  `CaptureBuffer` (lock-free queue + drift resampling), `AudioInputCapture` (choices, state).
- `Source/Plugin/`: the processor (parameters, link ↔ host sync, direct-MIDI fallback).
- `Source/Gui/`: the panel, drawn only from `PanelModel` (a port of the app's SwiftUI panel).
- `tests/`: unit tests. `tools/`: registry generator, panel snapshot, link check, capture check.

## Not ported yet

The LFO ASSIGN cable drag, right-click menus and tooltips, encoder push (Settings menu) and the
card-slot browser: use the app for those (**Show in EVIL PET Studio**).
