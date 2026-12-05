#pragma once
#include "Model/PanelModel.h"
#include <juce_gui_basics/juce_gui_basics.h>
#include <optional>

namespace evp {

/// The panel's colours, ported from PanelPalette.swift: full colour while the MIDI adapter is
/// there, powered-off grey when it is not. Metal, grip and key whites are multipliers on the
/// greys, which keeps the knobs' and keys' texture in both states.
struct Palette {
    juce::Colour enclosure, enclosureEdge;
    /// Printed legends, ticks and knob pointers.
    juce::Colour ink;
    double metalScale, gripScale, keyScale;
    juce::Colour oledBackground, oledText, recordCap;
    /// When set, every LED is this flat grey with no glow (powered off).
    std::optional<juce::Colour> ledOff;

    static const Palette connected;
    static const Palette disconnected;
    /// Only adapter availability changes the colours; an unverified PET stays in full colour.
    static const Palette& forStatus(HardwareStatus status);

    juce::Colour metal(double white) const { return grey(white * metalScale); }
    juce::Colour grip(double white) const { return grey(white * gripScale); }
    juce::Colour key(double white) const { return grey(white * keyScale); }
    juce::Colour keycap() const { return key(0xE5 / 255.0); }
    bool powered() const { return !ledOff.has_value(); }
    /// Coloured panel text: grey when powered off, never dimmed like an LED.
    juce::Colour printed(juce::Colour colour) const { return ledOff.value_or(colour); }

private:
    static juce::Colour grey(double white);
};

/// Fixed colours from Theme.swift and KeyStateBadge.swift.
namespace theme {
inline const juce::Colour ledBlue {0xff3478ff};
inline const juce::Colour ledRed = juce::Colour::fromFloatRGBA(1.0f, 0.16f, 0.20f, 1.0f);
inline const juce::Colour ledPink = juce::Colour::fromFloatRGBA(1.0f, 0.35f, 0.85f, 1.0f);
inline const juce::Colour keyGreen = juce::Colour::fromFloatRGBA(0.2f, 0.85f, 0.35f, 1.0f);
inline const juce::Colour keyGrey = juce::Colour::fromFloatRGBA(0.55f, 0.55f, 0.55f, 1.0f);
inline const juce::Colour keyAmber = juce::Colour::fromFloatRGBA(1.0f, 0.68f, 0.1f, 1.0f);

/// LED colour of LFO 1 / 2 / 3 (manual: blue, red, pink).
juce::Colour lfoColour(int lfo);
/// Marker colour of a value's origin (grey, orange, green).
juce::Colour originColour(Origin origin);
/// RECORD / BYPASS / PLAY LED colour; nullopt when unknown (LED dark).
std::optional<juce::Colour> keyColour(KeyIndicator indicator);
} // namespace theme

/// Fonts standing in for SF Pro: condensed heavy italic legends, monospaced values.
namespace fonts {
juce::Font legend(float size, bool heavy = true);
juce::Font plain(float size, bool bold = false, bool italic = false);
juce::Font mono(float size, bool bold = false);
} // namespace fonts

} // namespace evp
