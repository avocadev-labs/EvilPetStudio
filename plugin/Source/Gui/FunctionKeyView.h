#pragma once
#include "Model/PanelActions.h"
#include "Palette.h"
#include <functional>

namespace evp {

/// Small square function key with its legend above (FunctionKey in PanelKeys.swift): CLEAR/UP,
/// RANDOM, LFO ASSIGN, LFO SELECT. Reports a click, a 1-second hold (fired while still down, as on
/// the hardware), and either with SHIFT as it was at key-down. A ring fills while a hold matters.
class FunctionKeyView final : public juce::Component, private juce::Timer {
public:
    static constexpr float capSize = 54.0f;
    static constexpr float holdSeconds = 1.0f;
    /// Legend, 6 pt gap, cap.
    static constexpr float totalHeight = 22.0f + 6.0f + capSize;

    /// `holdMatters(shiftAtPress)` says whether a hold does something (draws the ring).
    FunctionKeyView(juce::String title, juce::String subtitle, std::function<bool(bool)> holdMatters,
                    std::function<void(PressKind)> onPress);

    /// `shift` = effective SHIFT now; `glow` = the bezel's edge light.
    void update(bool shift, juce::Colour glow, const Palette& palette);
    /// Centre of the cap in this component's coordinates (the joining line runs through it).
    juce::Point<float> capCentre() const;

    void paint(juce::Graphics& g) override;
    void mouseDown(const juce::MouseEvent&) override;
    void mouseUp(const juce::MouseEvent&) override;

private:
    void timerCallback() override;
    float progress() const;

    juce::String title, subtitle;
    std::function<bool(bool)> holdMatters;
    std::function<void(PressKind)> onPress;
    bool shift = false;
    juce::Colour glow = theme::ledPink;
    const Palette* palette = &Palette::connected;
    bool down = false, shiftAtPress = false, holdFired = false;
    double pressedAt = 0.0;
};

} // namespace evp
