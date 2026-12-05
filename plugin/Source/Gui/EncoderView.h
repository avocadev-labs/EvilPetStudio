#pragma once
#include "Model/PanelActions.h"
#include "Palette.h"

namespace evp {

/// The large endless encoder with LOAD PC under it (EncoderView + EndlessEncoderView in the app).
/// Drag vertically or scroll to step the Program Change; LOAD sends it.
class EncoderView final : public juce::Component {
public:
    static constexpr float diameter = 96.0f;
    /// Knob frame (diameter + 10), 6 pt gap, the LOAD capsule.
    static constexpr float knobFrame = diameter + 10.0f;
    static constexpr float loadHeight = 15.0f;
    static constexpr float totalHeight = knobFrame + 6.0f + loadHeight;
    static constexpr float totalWidth = knobFrame;

    explicit EncoderView(PanelActions& actions);

    void update(int program, const Palette& palette);
    void paint(juce::Graphics& g) override;
    void mouseDown(const juce::MouseEvent& event) override;
    void mouseDrag(const juce::MouseEvent& event) override;
    void mouseUp(const juce::MouseEvent& event) override;
    void mouseWheelMove(const juce::MouseEvent& event, const juce::MouseWheelDetails& wheel) override;
    void mouseEnter(const juce::MouseEvent&) override { hovering = true; repaint(); }
    void mouseExit(const juce::MouseEvent&) override { hovering = false; repaint(); }

private:
    juce::Rectangle<float> loadButton() const;
    juce::Point<float> knobCentre() const { return {(float) getWidth() / 2.0f, knobFrame / 2.0f}; }

    PanelActions& actions;
    int program = 1;
    const Palette* palette = &Palette::connected;
    bool hovering = false, pressingLoad = false;
    int dragSteps = 0;
    float wheelAccumulator = 0.0f;
};

} // namespace evp
