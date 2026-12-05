#pragma once
#include <array>

namespace evp {

/// One physical knob, numbered as in the manual (7–18). Mirrors PanelLayout.swift.
struct KnobSlot {
    int id;
    /// Parameter ids of the primary and SHIFT layers; nullptr = follows the selected LFO.
    const char* primaryId;
    const char* shiftId;
    const char* primaryLabel;
    const char* shiftLabel;
    /// Legends printed at the CCW / CW ends; nullptr when the panel prints none.
    const char* lowEnd;
    const char* highEnd;
};

inline constexpr std::array<KnobSlot, 12> knobSlots {{
    {7, "position", "spread", "POSITION", "/spread*", nullptr, nullptr},
    {8, "size", "cloud", "SIZE", "/cloud*", "reverse", "forward"},
    {9, "pitch", "detune", "PITCH", "/detune*", "-2oct", "+2oct"},
    {10, "grains", "shape", "GRAINS", "/shape*", "random", "constant"},
    {11, "saturator", "diffuse", "SATURATOR", "/diffuse*", nullptr, nullptr},
    {12, "mix", "volume", "MIX", "/volume*", "source", "grains"},
    {13, "attack", "sustain", "ATTACK", "/sustain*", nullptr, nullptr},
    {14, "release", "decay", "RELEASE", "/decay*", nullptr, nullptr},
    {15, "filterFrequency", "filterResonance", "FILTER", "/reso*", nullptr, nullptr},
    {16, "reverbAmount", "reverbShimmer", "REVERB", "/shimmer*", nullptr, nullptr},
    {17, "reverbTail", "reverbTone", "TAIL", "/tone*", nullptr, nullptr},
    {18, nullptr, nullptr, "LFO SPEED", "/type*", nullptr, nullptr},
}};

/// The LFO SPEED / type knob, whose parameters follow the selected LFO.
inline constexpr int lfoSpeedSlotId = 18;

/// Bottom-row knob ids followed by a printed section divider.
inline constexpr std::array<int, 3> dividerAfter {14, 15, 17};

} // namespace evp
