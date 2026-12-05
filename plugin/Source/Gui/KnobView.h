#pragma once
#include "Model/PanelActions.h"
#include "Model/PanelLayout.h"
#include "Palette.h"

namespace evp {

/// One knob cell (KnobCell + KnobView in the app): the metal knob with its printed scale, the
/// modulation LED and origin dot, the end legends, the panel legend, and both layers' values.
/// Drag vertically to change (⌥ fine), scroll (⌥ = 5 steps), double-click to reset.
class KnobView final : public juce::Component {
public:
    static constexpr float diameter = 74.0f;
    /// The knob's frame (diameter + 22), as in KnobView.swift.
    static constexpr float frameSize = diameter + 22.0f;

    KnobView(const KnobSlot& slot, PanelActions& actions);

    /// Shows a new state; `shift` selects the highlighted layer, `palette` the colours.
    void update(const KnobState& state, bool shift, int lfoSelection, const Palette& palette);
    /// Natural height of the cell's content (with or without end legends).
    float contentHeight() const;

    void paint(juce::Graphics& g) override;
    void mouseDown(const juce::MouseEvent& event) override;
    void mouseDrag(const juce::MouseEvent& event) override;
    void mouseUp(const juce::MouseEvent& event) override;
    void mouseDoubleClick(const juce::MouseEvent& event) override;
    void mouseWheelMove(const juce::MouseEvent& event, const juce::MouseWheelDetails& wheel) override;
    void mouseEnter(const juce::MouseEvent&) override { setHover(true); }
    void mouseExit(const juce::MouseEvent&) override { setHover(false); }
    bool hitTest(int x, int y) override;

private:
    juce::Point<float> knobCentre() const;
    void send(int value);
    void setHover(bool isHovering);
    void paintKnob(juce::Graphics& g, juce::Point<float> centre) const;
    void paintLed(juce::Graphics& g, juce::Point<float> centre) const;
    void paintTexts(juce::Graphics& g, float top) const;

    const KnobSlot& slot;
    PanelActions& actions;
    KnobState state;
    bool shift = false;
    int lfoSelection = 1;
    const Palette* palette = &Palette::connected;
    bool hovering = false;
    int dragStart = -1;
    int lastSent = -1;
    float wheelAccumulator = 0.0f;
};

} // namespace evp
