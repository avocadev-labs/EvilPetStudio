# EVIL PET Link, protocol v1

How the **Evil Pet Studio VST3** (`plugin/`) and **EVIL PET Studio** (this app) work as one.

- **The app is the authority.** It owns the PET's MIDI port, the parameter state, PLAY / RECORD /
  BYPASS key states, SHIFT, the LFO selection, software LFOs, function keys and the OLED. A
  plug-in instance is a remote front panel: it shows what the app sends and asks the app to act.
  So there is only ever one MIDI writer, and the plug-in and the app always look and act the same.
- **Transport:** OSC 1.0 over UDP on `127.0.0.1` only. Swift: `Sources/EvilPetCore/Link/` (codec,
  requests, subscribers) and `Sources/EvilPetStudio/Link/` (server, snapshot). C++:
  `plugin/Source/Link/`. Keep `LinkProtocol.swift` and `LinkProtocol.h` in step.
- **Ports:** the app listens on **47600**. Each plug-in instance listens on the first free port of
  **47601–47632**. (47400–47521 belong to Avocado Bridge, AVO BOP and AVO ROUTE.)

## Liveness

A plug-in sends `/evp/discover <port>` once a second. The app subscribes it (or renews its 4 s
lease) and from then on sends it the panel state. The app sends `/evp/hello` at least once a
second; a plug-in treats the app as gone after 3.5 s without one, or at once on `/evp/bye` (app
quit). Unlinked, the plug-in keeps discovering, so it relinks when the app starts.

## State: diffed snapshots

The app describes its whole panel as keyed messages (`param:<id>`, `knob:<0-11>`, `panel`,
`key:<name>`, `oled`, `card`). At 30 Hz, only while at least one plug-in is subscribed, each
subscriber is sent the keys whose bytes changed since its last update. A new subscriber, or one
that sends `/evp/state`, gets everything. The hello always comes first.

## App → plug-in

| Address | Arguments | Meaning |
|---|---|---|
| `/evp/hello` | version | heartbeat |
| `/evp/param` | id, value 0–127, origin `unknown`/`app`/`hardware` | a parameter's base value (never the LFO-modulated one, so automation lanes don't follow the LFO) |
| `/evp/knob` | index, activeId, otherId, position, activeText, otherText, led, ledLevel (float), origin | one knob as the Panel tab draws it; `position` includes live software-LFO modulation; `led` = `none`/`primary`/`secondary`/`both`/`lfo` |
| `/evp/panel` | hardware `connected`/`unverified`/`disconnected`, shift, lfo 1–3, petLfo 0–3, canUndo, program (1-based), status | panel-wide state |
| `/evp/keystate` | `record`/`bypass`/`play`, indicator, mark | key LED (`confirmedOn`, `confirmedOff`, `unconfirmedOn`, `unconfirmedOff`, `unknown`) and its label (`ON ✓`, `OFF?`, `?`) |
| `/evp/oled` | blob, 1024 bytes | the 128×64 OLED, row-major, MSB first, rendered by the app's `OLEDComposer` |
| `/evp/card` | state, detail | the SD slot line (`CARD CONNECTED` + volume summary) |
| `/evp/bye` | | the app is quitting |

## Plug-in → app (each starts with the sender's listening port)

| Address | Then | Effect in the app |
|---|---|---|
| `/evp/discover` | | subscribe / renew |
| `/evp/state` | | resend everything |
| `/evp/set` | id, value 0–127 | `setValue` (knob drag, host automation) |
| `/evp/reset` | id | `reset` (double-click) |
| `/evp/key` | `record`/`bypass`/`play`/`shift`, down 0/1 | RECORD / BYPASS / SHIFT toggle on down; PLAY gets down and up |
| `/evp/function` | `clear`/`random`/`lfoAssign`/`lfoSelect`, `click`/`hold`/`shiftClick`/`shiftHold` | `press(key, kind)` |
| `/evp/lfo` | 1–3 | select the LFO |
| `/evp/encoder` | steps | move the Program Change target |
| `/evp/program` | 0–127 | select and load that Program Change (the plug-in's automatable preset index) |
| `/evp/load` | | LOAD PC |
| `/evp/oledmode` | | EDIT → WAVE → FM RADIO |
| `/evp/undo` | | undo the last function |
| `/evp/open` | | bring the editor window forward |
| `/evp/leave` | | unsubscribe now |

Requests are validated (`LinkRequest`): unknown ids, out-of-range values or ports, and requests
from a port that never discovered are dropped.

## Plug-in side

- **Parameters:** the 39 manual-documented CCs (ids unchanged since 0.1.0) plus `preset`. When the
  app reports a value, the plug-in sets its parameter (Live sees it) and records it as already
  sent, so nothing echoes. Host automation and panel drags are sent as `/evp/set`.
- **Opening a Live set sends nothing.** Linked, the panel shows the app's (the hardware's) state.
  The values saved in the set are kept: **Recall set values** sends them.
- **Without the app** the plug-in falls back to sending CCs to a MIDI output chosen in its bar,
  with plain values and no function keys. Never run that next to the app on the same port.

## Debugging

`python3 scripts/link_probe.py watch` prints what the running app sends. `scripts/e2e_link.sh`
(after `./build.sh`) runs a copy of the app on the virtual EVIL PET under its own defaults domain
and checks the whole protocol without touching the hardware.
