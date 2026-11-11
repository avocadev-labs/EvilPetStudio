#pragma once
#include "Palette.h"
#include <functional>

namespace evp {

/// Large keycap with an LED window and its legend underneath (Keycap in PanelKeys.swift):
/// RECORD, BYPASS, SHIFT, PLAY. Reports press (true) and release (false).
class Keycap final : public juce::Component {
public:
    static constexpr float capWidth = 98.0f;
    static constexpr float capHeight = 88.0f;
    /// Cap, 4 pt gap, legend.
    static constexpr float totalHeight = capHeight + 4.0f + 22.0f;

    enum class Style { white, record };

    Keycap(juce::String title, Style style, std::function<void(bool)> onPress);

    /// `subtitle` is the "/…" legend part; `led` nullopt = dark window.
    void update(const juce::String& subtitle, std::optional<juce::Colour> led, const Palette& palette);

    void paint(juce::Graphics& g) override;
    void mouseDown(const juce::MouseEvent&) override;
    void mouseUp(const juce::MouseEvent&) override;

private:
    juce::String title, subtitle;
    Style style;
    std::function<void(bool)> onPress;
    std::optional<juce::Colour> led;
    const Palette* palette = &Palette::connected;
    bool pressed = false;
};

} // namespace evp
