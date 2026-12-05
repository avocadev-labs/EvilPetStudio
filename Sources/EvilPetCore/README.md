# EvilPetCore

UI-free logic. Every unit here is covered by `Tests/EvilPetCoreTests`.

- `Parameters/`
  - `ParameterRegistry` is the single source of truth: CC numbers, kinds, enum bands, TX values and provenance.
  - `PanelLayout` and `SurfaceLayout` hold the knob pairs (primary/SHIFT) and the surface sections.
  - `CapabilityMatrix` lists what is reachable over MIDI.
  - `ValueCodec` handles conversion and display.
- `Audio/` (OLED level meter; real-time safe, see docs/AUDIO_METER.md)
  - `LevelAnalyzer` measures one block (vDSP peak, sum of squares, clip) on the audio thread.
  - `LevelBlockRing` is the lock-free SPSC hand-off from the audio thread to the UI.
  - `StereoMeter`/`ChannelMeter` handle peak/RMS ballistics, the VU option, peak hold and clip hold. `MeterScale` is the IEC deflection.
- `MIDI/`
  - `MIDIMessage`, `MIDIParser` (bytes) and `UMPCodec` (CoreMIDI event lists).
  - `CCThrottle` rate-limits per CC and always delivers the last value.
  - `EchoSuppressor` is the THRU feedback-loop guard.
  - `MIDITransport` is the protocol, with two implementations: `CoreMIDITransport` and `VirtualEvilPet` (hardware-free).
  - `MIDIEngine` is a serial queue that owns the throttle and the echo suppressor, so no MIDI work runs on the main thread.
- `State/`
  - `HardwareState` holds the values plus their origin (unknown / app / hardware).
  - `MIDISettings` is validated at decode time, plus the preference store.
  - `MonitorLog` and `MIDIStatistics`.
- `Controller/`
  - `StudioController` is the main-actor model the UI binds to.
  - The `+Connection` file covers ports, auto-select, Identify, reconnection and the CC49 test.
  - The `+Keys` file covers PLAY, RECORD, BYPASS, the encoder and panic.
  - `InboundRouter` holds the pure routing rules.
- `Card/` (the SD card Sample Browser; rules from the official manual, fw 1.29)
  - `WAVInfo` walks a RIFF file's chunks without reading the audio. `EvilPetCompatibility` applies the LOAD WAV rules and FAT-safe name checks.
  - `EVLPreset` is a read-only summary of an `.evl`; its `file` key is a bare WAV name in the same folder.
  - `CardIndex` scans the card, pairs presets with WAVs, searches, sorts, and says which renames need confirmation.
  - `CardNaming` makes names FAT-safe and unique (case-insensitive). `WAVEncoder` writes 48 kHz 24-bit mono files and computes waveform peaks.
  - `CardFileService` handles staged, no-overwrite writes, data-only copies, `._` sidecar removal, and AVFoundation conversion.
- `Sync/` (CLOUDY.WAV two-way card sync; see docs/CARD_SYNC.md)
  - `SyncScanner` lists WAVs, presets and folders, and hashes only files whose size or date moved. `SyncPlanner` is the pure diff: baseline × Mac × card → actions, renames and conflicts.
  - `SyncReferences` warns when a preset would lose its WAV. `SyncApplier` re-checks, backs up, stages and journals every write. `SyncStore` keeps the per-card baseline.
