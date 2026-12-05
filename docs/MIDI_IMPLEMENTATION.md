# EVIL PET MIDI implementation — verified facts

Sources, in order of authority for *behaviour*:

1. **Firmware 1.63 code** (`evilpet1p63.fw`, MD5 `0c25e9e93fd969133b165ed4846815d5`), read by
   disassembly. Nothing was modified or flashed. Addresses are virtual addresses (`VA = 0xC0000000 + file offset − 0x200`).
2. **Official manual**: the MIDI IMPLEMENTATION CHART on pp. 28–30 of `Evil_manual.pdf`.
3. **Release notes** in `Evil_update.zip` (v1.08 … v1.72).
4. midi.guide (a transcription of the manual chart; it has a typo for SQUARE, 56–63).

`ParameterRegistry.swift` encodes all of this. The tests in `ParameterRegistryTests` pin it down.

## Firmware 1.72 (checked 2026-11-16)

Sources: the release notes `!_README_!_EVIL_UPDATE_NOTES.txt` in `Evil_update.zip` (downloaded
2026-11-16, `evilpet1p72.fw` MD5 `b45dcdc2d8455ced79b61b4445ddf31e`), the current official manual
(Google Doc linked from endorphin.es/modules/p/evil-pet), and Endorphin.es support (Andreas, 2026-11-16).

Release notes, verbatim:

> Release notes V1.72: 16-NOV-2026
> - Added LINE L / LINE R / L+R input selection for recording and granular processing.
> - Improved identification of the current preset when saving.
> - Added MIDI Start/Stop playback control. Enable MIDI > RX TRANSPORT > ON.

| Item | Verified | How the app handles it |
|---|---|---|
| MIDI Start 0xFA / Stop 0xFC → PLAY / STOP | Release notes + support | Setup › **PLAY sends** = *MIDI Start / Stop*. Opt-in: the PET can't report its firmware or RX TRANSPORT. |
| MENU › MIDI › RX TRANSPORT | Release notes; the string `RX TRANSPORT:` sits between `RECEIVE CC:` and `MIDI CHANNEL:` in the 1.72 image | Setup hint, checklist, Settings row (hardware only). |
| Continue 0xFB | **Not documented** | Never sent, in either method. (Before this change PLAY sent Continue + CC58 + note 60, and STOP sent CC58 = 0 + Stop.) |
| Transport feedback from the PET | **Not documented**: the manual says clock is "RX only", and no transport output is described | A sent Start stays INFERRED (amber). Only the PET's own CC58 makes PLAY CONFIRMED. In Start/Stop mode the app never sends CC58, so any CC58 that arrives is the PET's own. Whether a received Start makes the PET transmit CC58 is **untested**. |
| LINE L / LINE R / L+R | Release notes: no MIDI named. **The 1.72 CC map is byte-identical to 1.63** (41 entries; 1.72 table at file offset 0xB2EE0). No CC 6/98/99, so no NRPN. | Hardware only. The `CHANNEL:` string follows `INPUT:` (INPUT SOURCE menu) in the image, so that is probably where it lives (inferred, not documented). |
| BPM / LFO-division display | Not in the release notes or the manual | Not implemented. |

The manual's LFO section also says: "MIDI STOP and further MIDI PLAY message will restart the LFO
cycle when it is synced to the external MIDI clock". So with Start/Stop selected, PLAY and STOP
also restart a clock-synced LFO.

**CC58 / CC59 are now in the official chart**: "58 PLAY ENABLE 0…63=OFF, 64…127=ON", "59 BYPASS
ENABLE 0…63=OFF, 64…127=ON" (and "69 RECORD ENABLE", the same). They are `.manualChart` and no longer
opt-in. The CC map tables below still describe fw 1.63, which 1.72 matches.

## CC map (fw 1.63, table at 0xC00AEBF8, 41 entries)

Handled: 1, 7, 11, 39–47, 49, 50, 58, 59, 69–73, 75–87, 91–97. Any other CC is ignored.

| CC | Parameter | Panel | Notes |
|---|---|---|---|
| 1 | Expression | — | Expression morph. The device sends CC1 when its pedal moves. |
| 7 | Volume | MIX /volume* | 100 = 100 %. Global since fw v1.29. |
| 11 | Grains volume | — | MIDI only. |
| 39 / 41 | Saturator / Diffuse | SATURATOR /diffuse* | |
| 40 / 7 | Mix / Volume | MIX /volume* | |
| 49 / 42 | Position / Spread | POSITION /spread* | |
| 50 / 43 | Size / Cloud | SIZE /cloud* | |
| 44 / 45 | Pitch / Detune | PITCH /detune* | |
| 46 / 47 | Grains / Shape | GRAINS /shape* | |
| 73 / 79 | Attack / Sustain | ATTACK /sustain* | |
| 72 / 75 | Release / Decay | RELEASE /decay* | |
| 70 / 71 | Filter / Resonance | FILTER /reso* | |
| 91 / 94 | Reverb / Shimmer | REVERB /shimmer* | |
| 93 / 92 | Tail / Tone | TAIL /tone* | |
| 76–78 / 81–83 | LFO 1–3 speed / type | LFO SPEED /type* | The knob addresses the selected LFO. |
| 64 | Sustain pedal | — | Handled by the voice engine, not the CC map. |
| 69 | Record enable | RECORD | > 63 = on. |
| 74 | MPE timbre | — | Voice engine only; **not** in the CC map. |
| 80 | Filter type | menu | enum, see below |
| 84 | Saturator type | menu | enum, see below |
| 85 | Overtone volume | menu | 0…127 → 0…100 % |
| 86 | Overtone type | menu | enum, see below |
| 87 | Buffer overdub | menu | fw v1.56+. 0…127 → 0…100 %. |
| 95 | Reverb type | menu | enum, see below |
| 96 | Envelope → filter | menu | fw stores −100 + 200·v/127 (bipolar). The manual says 0…100 %. |
| 58 | PLAY | PLAY | Manual chart: PLAY ENABLE, 0…63 = OFF, 64…127 = ON. Sent by PLAY in the CC58 method. |
| 59 | BYPASS | BYPASS | Manual chart: BYPASS ENABLE, 0…63 = OFF, 64…127 = ON. |
| 97 | Radio frequency | menu | 76 + 32·v/127 MHz. Not in the manual. Opt-in. |
| 120 / 123 | All Sound Off / All Notes Off | — | Shuts off voices. |

## Discrete CC bands (fw compare ladders) and the values the device transmits

| CC | Option: range (TX value) | Differs from manual |
|---|---|---|
| 80 filter | Multimode 0–25 (10) · LP 26–51 (38) · HP 52–77 (64) · BP 78–103 (90) · Comb 104–127 (114) | BP/Comb split at 103/104, not 102/103 |
| 81–83 LFO | Sine 0–8 (4) · Tri 9–37 (28) · Saw 38–55 (46) · Square 56–73 (64) · Step 74–91 (82) · Fluct 92–109 (100) · Env 110–127 (118) | Manual leaves 9–18 undocumented |
| 84 saturator | Chorus 0–21 (10) · Feedback 22–43 (32) · Dist 44–64 (54) · Reducer 65–85 (75) · Crusher 86–106 (96) · Flanger 107–117 (112) · **Binaural 118–127 (123)** | Manual has no Binaural; it lists Flanger as 107–127 |
| 86 overtone | None 0–25 (12) · Sine 26–51 (38) · Tri 52–77 (64) · Saw 78–103 (90) · Square 104–127 (112) | Saw/Square split at 103/104 |
| 95 reverb | Plate L 0–31 (16) · Reverse 32–63 (48) · Room 64–95 (80) · Plate S 96–127 (112) | matches |

The firmware's internal LFO enum labels are ordered differently from the CC bands. The app
uses the manual's band names. Which LFO band really produces which waveform should be
confirmed by ear.

## What the device sends

- When SEND CC is on, moving a knob sends its CC. This covers **both layers**:
  - primary: 72, 73, 50, 49, 91, 70, 44, 46, 76 (77/78), 93, 40, 39;
  - SHIFT: 75, 79, 43, 42, 94, 71, 45, 47, 81 (82/83), 92, 7, 41.
  - Values are floor(v·128) clamped to 0–127. LFO types use the TX table above.
- Change listeners also send 1, 58, 59, 69, 85, 86, 87, 96 and 97.
- **Not sent:** menu changes to filter, saturator or reverb type (80/84/95).
- **No state dump** on preset load, and **no SysEx** handling at all. Incoming SysEx is only forwarded by THRU.
- A CC the device receives is not re-sent as a CC, but MIDI THRU (ON by default) mirrors every incoming byte. The app's echo suppressor exists because of that.
- On channel ANY (0), the device transmits on channel 1.

## Program Change

fw v1.56+ loads the preset at that **file index** in the folder of the last loaded preset.
A Program Change that arrives during a load is queued.

## Override behaviour (manual p. 30)

A received CC replaces the knob value at once. LFO modulation and the expression morph
still add on top. When CCs stop and the knob is moved, the knob takes over again. The app
therefore tracks each value's origin as *unknown*, *sent by app* or *from device knob*. It
never claims to know the device's full state.

## Panel key state (audited 2026-10-28, state manager rebuilt the same day)

| Key | Kind | MIDI out (app) | Device transmits | Can the app confirm it? |
|---|---|---|---|---|
| PLAY | hardware state (level CC, > 63 = on) | Setup › PLAY sends: CC58 + note 60 (default) **or** Start / Stop (fw 1.72+), never both; never Continue | CC58 0 / 127 on physical presses (capture 19:17) and on preset load | Yes, after a press on the device; never after an app send |
| RECORD | hardware state (level CC) | CC69 | CC69 127 / 0 on preset load; physical press not yet captured | Only via preset load until a press is captured |
| BYPASS | hardware state (level CC) | CC59 | CC59 0 / 127 on physical presses (capture 19:18) | Yes, after a press on the device |
| Keyboard (Control Surface) | notes 48–72 | Note on at the PLAY velocity on press, note off on release. Pitches the granular voice; does not start PLAY (hardware test 2026-10-28). Never releases the note 60 held by PLAY. | Nothing (THRU echo only) | No |
| SHIFT | editor-only latch / keyboard Shift | none | nothing | No: the device SHIFT LED is never driven |
| CLEAR/UP · INIT | hold = delete sample (PET only); SHIFT + hold = clear all software LFO assignments; right-click INIT | none (INIT: default CCs, sound params only) | — | n/a |
| RANDOM · R.MOD | momentary editor action | random CCs (sound params only) | — | n/a |
| LFO ASSIGN · EXPR | editor panel | none | — | n/a |
| LFO SELECT | editor selector | none | — | n/a |

**No query exists.** No state dump, no SysEx, no request CC (fw 1.63 disassembly). The device does
not acknowledge a received CC: sending CC59 returned only its THRU echo. So a state the app sent is
INFERRED (amber) until the device itself reports it (green / grey). THRU echoes are filtered by the
echo window and never count as reports.

**State manager** (`KeyStateTracker`): per key it keeps the requested state (app sends), the reported
state (device transmissions) and an aligned state (the user says what the hardware shows; sends
nothing). The newest wins; only a report is CONFIRMED. `KeyFeedbackPolarity` is the single place that
maps a device value to ON. Every UI path (keycap, Control Surface switch, settings Bypass, menu bar)
reads and acts through it, and the three keys are never restored from the saved parameter state at
launch. A click sends the absolute opposite of the best-known state (unknown → ON). **Resync** resets
the three keys to UNKNOWN and sends nothing. Software LFOs, RANDOM and INIT never address these keys.
