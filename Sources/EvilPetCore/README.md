# EvilPetCore

UI-free logic. Every unit here is covered by `Tests/EvilPetCoreTests`.

- `Parameters/`
  - `ParameterRegistry` is the single source of truth: CC numbers, kinds, enum bands, TX values and provenance.
  - `PanelLayout` and `SurfaceLayout` hold the knob pairs (primary/SHIFT) and the surface sections.
  - `CapabilityMatrix` lists what is reachable over MIDI.
  - `ValueCodec` handles conversion and display.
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
