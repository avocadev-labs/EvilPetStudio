# OLED L/R level meter

Real-time stereo meters in the bottom strip of the virtual OLED. They show **audio entering the
computer** from a selectable Core Audio input. They never show MIDI activity or simulated data.
Right-click the OLED for: Show Level Meters, Audio Input (device › stereo pair), Peak/RMS and VU
Ballistics. The same options are in Settings › *Audio input meter (OLED)*. Hiding the meters
restores the original full-height OLED layout and stops the capture.

## Pipeline

```
Core Audio input (AUHAL, output disabled)          real-time thread
  └ AudioUnitRender → preallocated Float32 buffers
  └ LevelAnalyzer.analyze  (vDSP peak + sum of squares, clip flag)
  └ LevelBlockRing.push    (SPSC, two atomics, drops when full, never blocks)
─────────────────────────────────────────────────────────────────────────────
AudioInputMeter, 30 Hz main-thread timer                            UI thread
  └ LevelBlockRing.drain   (merges every pending block)
  └ StereoMeter.step       (ballistics, peak hold, clip hold)
  └ OLEDMeterStrip.draw    (pixels into the OLED's PixelFrame)
```

The real-time rules for the callback: no allocation, no locks, no Objective-C, no Swift ARC.
Everything it touches lives in one raw `CaptureState` allocation, and the ring is reached through
`Unmanaged`. The pieces live here:

- `EvilPetCore/Audio`: analyzer, ring, ballistics, scale. These are UI-free and unit-tested.
- `EvilPetStudio/Audio`: device list, capture and the meter model.
- `EvilPetStudio/Panel/OLEDMeterStrip.swift`: the drawing.

When there is no live input, the reading is `.inactive` and the strip draws only a sparse dotted
baseline. Causes: hidden, no device, microphone access not granted, capture error, or no audio
callback for 0.5 s. Live silence draws empty bars and no baseline. Capture runs only while the
meters are shown and an OLED (window or popover) is on screen.

## Spec (shared by the app and the future plug-in)

| Item | Value |
|---|---|
| Strip rows (of 64) | separator 50 (every 2nd pixel); L glyph rows 52–56, bar 53–55; scale dots 57; R glyph rows 58–62, bar 59–61. Row 63 is unused because it sits under the bezel |
| Content above | rows 0–48 (`OLEDRows.withMeters`). Meters off = `OLEDRows.full`, the original layout |
| Bar | x 7…127 (121 px), segmented 2 lit / 1 dark. The peak hold is a 2-px solid block |
| Scale | IEC 60268-18 deflection (`MeterScale.deflection`): −20 dB = 50 %, −70 dB = 0. Dots at −40/−20/−10/−6/−3/0 dBFS |
| Clip | any sample ≥ 0.99885 (−0.01 dBFS). The channel label inverts (lit 5×5 box, dark letter) for 2 s |
| Peak bar | instant attack, fall 20 dB / 1.5 s |
| RMS bar | 300 ms exponential window (a sine reads 3.01 dB under its peak) |
| VU ballistics (option) | two cascaded one-poles, 300 ms to 99 %, the same rise and fall |
| Peak hold | true sample peak, held 1.5 s, then falls at 20 dB / 1.5 s |
| Floor | below −70 dBFS reads as −∞ |
| UI rate | 30 Hz. A tick whose reading equals the previous one skips the redraw |

## Reuse in the VST3/AU plug-in (JUCE, see JUCE_INTEGRATION.md)

The plug-in replaces only the source: its audio input bus instead of Core Audio.

1. **`processBlock`**: measure the main input bus before processing. Port `LevelAnalyzer`
   (use `FloatVectorOperations::findMinAndMax` and a sum of squares), then push a `LevelBlock`
   into a lock-free SPSC FIFO (`juce::AbstractFifo` with a preallocated array, or two
   `std::atomic<int>` indices as in `LevelBlockRing`). Do not allocate, lock or message the editor.
2. **Editor**: a 30 Hz `juce::Timer` drains the FIFO, runs a port of `ChannelMeter.step` with
   the constants above, and draws the strip into the same 128 × 64 pixel frame the OLED uses.
   Port `MeterScale` and `OLEDMeterStrip` 1:1, keeping the row numbers in this table.
3. **Inactive**: no blocks for 0.5 s (host stopped processing, bus disabled) → draw the inactive
   baseline. Never animate without input.

The Swift sources are the reference implementation. `Tests/EvilPetCoreTests/AudioMeterTests.swift`
gives expected values that a C++ port should reproduce: the −3 dB sine RMS, the release rate,
hold and clip timing, and the IEC points.
