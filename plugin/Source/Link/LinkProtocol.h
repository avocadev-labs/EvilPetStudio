#pragma once

/// EVIL PET Link: OSC over UDP on 127.0.0.1 between EVIL PET Studio (the app, which owns the MIDI
/// connection and all state) and plug-in instances (remote panels). Spec: docs/EVIL_PET_LINK.md.
/// The Swift side is Sources/EvilPetCore/Link/LinkProtocol.swift; keep the two in step.
namespace evp::link {

inline constexpr int appPort = 47600;
/// Each plug-in instance listens on the first free port of this range.
inline constexpr int firstInstancePort = 47601;
inline constexpr int lastInstancePort = 47632;
/// The plug-in re-subscribes every second; the app drops a subscriber after `leaseSeconds`.
inline constexpr int discoverIntervalMs = 1000;
/// The plug-in counts the app as gone after this long without a hello.
inline constexpr double helloTimeoutSeconds = 3.5;

// Plug-in → app. Every message starts with the sender's listening port (int32).
inline constexpr const char* discover = "/evp/discover";      // port
inline constexpr const char* requestState = "/evp/state";     // port
inline constexpr const char* set = "/evp/set";                // port, id, value 0–127
inline constexpr const char* reset = "/evp/reset";            // port, id
inline constexpr const char* key = "/evp/key";                // port, record|bypass|play|shift, down 0/1
inline constexpr const char* function = "/evp/function";      // port, clear|random|lfoAssign|lfoSelect, click|hold|shiftClick|shiftHold
inline constexpr const char* lfo = "/evp/lfo";                // port, 1–3
inline constexpr const char* encoder = "/evp/encoder";        // port, steps
inline constexpr const char* program = "/evp/program";        // port, 0–127 (select and load)
inline constexpr const char* loadProgram = "/evp/load";       // port
inline constexpr const char* oledMode = "/evp/oledmode";      // port
inline constexpr const char* undo = "/evp/undo";              // port
inline constexpr const char* resync = "/evp/resync";          // port
inline constexpr const char* open = "/evp/open";              // port
inline constexpr const char* leave = "/evp/leave";            // port

// App → plug-in.
inline constexpr const char* hello = "/evp/hello";            // version
inline constexpr const char* param = "/evp/param";            // id, value 0–127, origin
inline constexpr const char* knob = "/evp/knob";              // index, activeId, otherId, position, activeText, otherText, led, ledLevel, origin
inline constexpr const char* panel = "/evp/panel";            // hardware, shift, lfo, petLfo, canUndo, program, status
inline constexpr const char* keyState = "/evp/keystate";      // record|bypass|play, indicator, mark
inline constexpr const char* oled = "/evp/oled";              // blob 1024 bytes
inline constexpr const char* card = "/evp/card";              // state, detail
inline constexpr const char* bye = "/evp/bye";

} // namespace evp::link
