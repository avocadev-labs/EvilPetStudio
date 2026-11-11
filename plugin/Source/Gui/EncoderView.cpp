#include "EncoderView.h"
#include "GlassLed.h"
#include "Metal.h"
#include "PanelText.h"

namespace evp {
namespace {

/// Points of vertical drag per step (EndlessEncoderView.pointsPerStep).
constexpr float pointsPerStep = 9.0f;
constexpr float smoothScrollPerStep = 0.04f;

} // namespace

EncoderView::EncoderView(PanelActions& panelActions) : actions(panelActions) {}

void EncoderView::update(int newProgram, const Palette& newPalette) {
    program = newProgram;
    palette = &newPalette;
    repaint();
}

juce::Rectangle<float> EncoderView::loadButton() const {
    const auto font = fonts::legend(9.0f);
    const float width = text::width(font, "LOAD PC " + juce::String(program)) + 16.0f;
    return juce::Rectangle<float>(width, loadHeight).withCentre({(float) getWidth() / 2.0f, knobFrame + 6.0f + loadHeight / 2.0f});
}

void EncoderView::mouseDown(const juce::MouseEvent& event) {
    pressingLoad = loadButton().contains(event.position);
    dragSteps = 0;
}

void EncoderView::mouseDrag(const juce::MouseEvent& event) {
    if (pressingLoad)
        return;
    const int steps = juce::roundToInt(-(float) event.getDistanceFromDragStartY() / pointsPerStep);
    if (steps != dragSteps) {
        actions.turnEncoder(steps - dragSteps);
        dragSteps = steps;
    }
}

void EncoderView::mouseUp(const juce::MouseEvent& event) {
    if (pressingLoad && loadButton().contains(event.position))
        actions.loadProgram();
    pressingLoad = false;
}

void EncoderView::mouseWheelMove(const juce::MouseEvent&, const juce::MouseWheelDetails& wheel) {
    int steps = 0;
    if (wheel.isSmooth) {
        wheelAccumulator += wheel.deltaY;
        steps = (int) (wheelAccumulator / smoothScrollPerStep);
        wheelAccumulator -= (float) steps * smoothScrollPerStep;
    } else if (wheel.deltaY != 0.0f) {
        steps = wheel.deltaY > 0.0f ? 1 : -1;
    }
    if (steps != 0)
        actions.turnEncoder(steps);
}

void EncoderView::paint(juce::Graphics& g) {
    const auto& p = *palette;
    const auto centre = knobCentre();
    const float radius = diameter / 2.0f;

    // Ridged metal bezel.
    const auto bezel = juce::Rectangle<float>(diameter, diameter).withCentre(centre);
    juce::Path bezelPath;
    bezelPath.addEllipse(bezel);
    leds::drawGlow(g, bezelPath, juce::Colours::black.withAlpha(0.45f), 4.0f, {0, 3});
    g.setGradientFill(juce::ColourGradient(p.grip(0.30), centre.translated(radius * 0.6f, 0), p.grip(0.12),
                                           centre.translated(radius * 1.04f, 0), true));
    g.fillEllipse(bezel);
    metal::drawKnurl(g, centre, radius, 72, juce::Colours::white.withAlpha(0.10f), 0.8f);
    g.setColour(juce::Colours::black.withAlpha(0.5f));
    g.drawEllipse(bezel.reduced(0.5f), 1.0f);

    // Brushed aluminium cap.
    const auto cap = juce::Rectangle<float>(diameter * 0.72f, diameter * 0.72f).withCentre(centre);
    juce::Path capPath;
    capPath.addEllipse(cap);
    leds::drawGlow(g, capPath, juce::Colours::black.withAlpha(0.25f), 1.0f, {0, 1});
    metal::fillAngular(g, cap, {p.metal(0.92), p.metal(0.66), p.metal(0.84), p.metal(0.60), p.metal(0.90), p.metal(0.66), p.metal(0.92)});
    g.setGradientFill(juce::ColourGradient(juce::Colours::white.withAlpha(0.55f), cap.getRelativePoint(0.35f, 0.3f),
                                           juce::Colours::white.withAlpha(0.0f),
                                           cap.getRelativePoint(0.35f, 0.3f).translated(diameter * 0.5f, 0), true));
    g.fillEllipse(cap);
    g.setColour(juce::Colours::black.withAlpha(0.25f));
    g.drawEllipse(cap.reduced(0.35f), 0.7f);
    g.setColour(juce::Colours::white.withAlpha(0.35f));
    g.drawEllipse(cap.reduced(1.0f), 0.5f);

    if (hovering) {
        g.setColour(p.ink.withAlpha(0.3f));
        g.drawEllipse(juce::Rectangle<float>(knobFrame, knobFrame).withCentre(centre).reduced(1.0f), 2.0f);
    }

    const auto load = loadButton();
    g.setColour(p.ink.withAlpha(0.6f));
    g.drawRoundedRectangle(load.reduced(0.5f), loadHeight / 2.0f, 1.0f);
    g.setColour(p.ink);
    g.setFont(fonts::legend(9.0f));
    g.drawText("LOAD PC " + juce::String(program), load, juce::Justification::centred, false);
}

} // namespace evp
