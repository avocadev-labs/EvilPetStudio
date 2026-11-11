#pragma once
#include "Palette.h"

namespace evp::text {

/// Height of a panel legend line (18 pt name).
inline constexpr float legendHeight = 22.0f;

/// Width of `text` in `font`.
float width(const juce::Font& font, const juce::String& text);

/// A panel legend in the hardware style (PanelLabel in PanelKeys.swift): the heavy condensed
/// italic name plus a lighter "/secondary*", centred on `centreX` with its top at `top`. Under
/// SHIFT the name dims and the secondary turns red, without changing width.
void drawLegend(juce::Graphics& g, const juce::String& primary, const juce::String& secondary, bool highlightSecondary,
                float centreX, float top, const Palette& palette);

/// Single-line text centred on `centreX`, shrunk (down to 60 %) to fit `maxWidth`.
void drawFitted(juce::Graphics& g, const juce::String& text, juce::Font font, float centreX, float top, float height,
                float maxWidth);

} // namespace evp::text
