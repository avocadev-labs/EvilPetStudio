#pragma once
#include <juce_core/juce_core.h>
#include <array>
#include <cstdint>

namespace evp {

/// What the hardware connection looks like from EVIL PET Studio (ConnectionPresence.HardwareStatus).
/// The panel is coral unless the MIDI adapter is offline (grey), exactly as in the app.
enum class HardwareStatus { connected, unverified, disconnected };

/// The knob's top-right LED. `lfo` is the LFO SPEED knob's value LED (colour = selected LFO,
/// red under SHIFT); the others show what the selected software LFO modulates.
enum class LedKind { none, primary, secondary, both, lfo };

/// Where a value came from (ValueOrigin): drawn as the tiny dot under each knob.
enum class Origin { unknown, app, hardware };

/// RECORD / BYPASS / PLAY LED state (KeyIndicator): green, grey, amber, or dark with "?".
enum class KeyIndicator { unknown, confirmedOn, confirmedOff, unconfirmedOn, unconfirmedOff };

struct KnobState {
    /// Parameter the knob addresses on the current layer, and the one on the other layer.
    juce::String activeId, otherId;
    /// Knob position 0–127, including live software-LFO modulation.
    int position = 0;
    /// Formatted values, e.g. "59%" and "/72%" (the other layer's value carries the slash).
    juce::String activeText, otherText;
    LedKind led = LedKind::none;
    /// For LedKind::lfo: brightness 0–1.
    float ledLevel = 0.0f;
    Origin origin = Origin::unknown;
};

struct LevelKeyState {
    KeyIndicator indicator = KeyIndicator::unknown;
    /// Subtitle state mark, e.g. "✓", "sent", "?".
    juce::String mark = "?";
};

/// Everything the front panel shows. Filled from EVIL PET Studio over the link, or from the
/// plug-in's own parameters when the app is not running (`linked` false).
struct PanelModel {
    bool linked = false;
    HardwareStatus hardware = HardwareStatus::disconnected;
    bool shift = false;
    /// Selected LFO 1–3 (LFO SELECT LEDs, LFO SPEED knob colour).
    int lfoSelection = 1;
    /// Last LFO the PET itself reported, 0 = unknown ("PET: ?").
    int hardwareLfoSeen = 0;
    bool canUndo = false;
    /// The status line under the panel (function results, hints); may be empty.
    juce::String status;
    /// In the order of `knobSlots`.
    std::array<KnobState, 12> knobs;
    LevelKeyState record, bypass, play;
    /// Program Change the encoder addresses, 1-based.
    int program = 1;
    /// 128 × 64 OLED pixels, row-major, MSB first: bit (y * 128 + x).
    std::array<std::uint8_t, 1024> oled {};
    /// SD slot: "CARD CONNECTED", "NO CARD", "CHOOSE CARD"; detail is the volume line.
    juce::String cardState = "NO CARD", cardDetail;

    bool oledPixel(int x, int y) const {
        const int bit = y * 128 + x;
        return (oled[(size_t) (bit >> 3)] >> (7 - (bit & 7))) & 1;
    }
};

} // namespace evp
