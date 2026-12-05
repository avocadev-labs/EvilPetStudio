#pragma once
#include "Palette.h"

namespace evp {

/// LED sizes on the panel (LEDSize in KnobView.swift).
namespace ledSize {
inline constexpr float knob = 14.0f;
inline constexpr float lfoSelect = 13.0f;
inline constexpr float card = 7.0f;
inline constexpr float keyWindowWidth = 34.0f;
inline constexpr float keyWindowHeight = 10.0f;
} // namespace ledSize

/// Panel LEDs, ported from LEDView and GlassLED in KnobView.swift.
namespace leds {

/// A lens LED: dark when `level` is 0, the colour with a hot spot and glow when lit, flat grey when
/// powered off. `tintedRim` keeps a ring of the colour while dark (LFO 1 / 2 / 3 row).
void drawLens(juce::Graphics& g, juce::Point<float> centre, float size, juce::Colour colour, float level,
              const Palette& palette, bool tintedRim = false);

enum class GlassStyle { blue, red, dual };

/// A lit modulation LED as a glass marble; `dual` holds blue light left and red right.
void drawGlass(juce::Graphics& g, juce::Point<float> centre, float size, GlassStyle style, const Palette& palette);

/// A soft glow (blurred shadow) of `colour` around `path`.
void drawGlow(juce::Graphics& g, const juce::Path& path, juce::Colour colour, float radius,
              juce::Point<int> offset = {});

} // namespace leds
} // namespace evp
