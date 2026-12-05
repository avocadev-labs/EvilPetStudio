#include "FunctionKeyView.h"
#include "GlassLed.h"
#include "PanelText.h"

namespace evp {
namespace {

constexpr int ringFrameHz = 30;

PressKind pressKind(bool shift, bool held) {
    if (shift)
        return held ? PressKind::shiftHold : PressKind::shiftClick;
    return held ? PressKind::hold : PressKind::click;
}

double now() { return juce::Time::getMillisecondCounterHiRes() / 1000.0; }

} // namespace

FunctionKeyView::FunctionKeyView(juce::String keyTitle, juce::String keySubtitle, std::function<bool(bool)> holdMattersFor,
                                 std::function<void(PressKind)> pressHandler)
    : title(std::move(keyTitle)), subtitle(std::move(keySubtitle)), holdMatters(std::move(holdMattersFor)),
      onPress(std::move(pressHandler)) {}

void FunctionKeyView::update(bool isShift, juce::Colour newGlow, const Palette& newPalette) {
    shift = isShift;
    glow = newGlow;
    palette = &newPalette;
    repaint();
}

juce::Point<float> FunctionKeyView::capCentre() const {
    return {(float) getWidth() / 2.0f, 22.0f + 6.0f + capSize / 2.0f};
}

float FunctionKeyView::progress() const {
    return down ? (float) juce::jlimit(0.0, 1.0, (now() - pressedAt) / holdSeconds) : 0.0f;
}

void FunctionKeyView::mouseDown(const juce::MouseEvent&) {
    down = true;
    shiftAtPress = shift;
    holdFired = false;
    pressedAt = now();
    startTimerHz(ringFrameHz);
    repaint();
}

void FunctionKeyView::mouseUp(const juce::MouseEvent&) {
    if (!down)
        return;
    down = false;
    stopTimer();
    if (!holdFired)
        onPress(pressKind(shiftAtPress, false));
    repaint();
}

void FunctionKeyView::timerCallback() {
    if (down && !holdFired && progress() >= 1.0f) {
        holdFired = true;
        onPress(pressKind(shiftAtPress, true));
    }
    repaint();
}

void FunctionKeyView::paint(juce::Graphics& g) {
    const auto& p = *palette;
    text::drawLegend(g, title, subtitle, shift, (float) getWidth() / 2.0f, 0.0f, p);

    // White cap in a clear / silver bezel, softly lit at its edge.
    const auto bezel = juce::Rectangle<float>(capSize, capSize).withCentre(capCentre());
    juce::Path bezelPath;
    bezelPath.addRoundedRectangle(bezel, 8.0f);
    if (p.powered())
        leds::drawGlow(g, bezelPath, glow.withAlpha(0.35f), 5.0f);
    leds::drawGlow(g, bezelPath, juce::Colours::black.withAlpha(0.28f), 3.0f, {0, 3});
    g.setGradientFill(juce::ColourGradient(p.metal(0.97).withAlpha(0.7f), bezel.getTopLeft(),
                                           p.metal(0.75).withAlpha(0.45f), bezel.getBottomLeft(), false));
    g.fillPath(bezelPath);
    g.setGradientFill(juce::ColourGradient(p.metal(0.98), bezel.getTopLeft(), p.metal(0.55), bezel.getBottomLeft(), false));
    g.drawRoundedRectangle(bezel.reduced(0.7f), 8.0f, 1.4f);

    const auto cap = bezel.reduced(6.0f).translated(0.0f, down ? 1.5f : 0.0f);
    juce::Path capPath;
    capPath.addRoundedRectangle(cap, 5.0f);
    leds::drawGlow(g, capPath, juce::Colours::black.withAlpha(down ? 0.08f : 0.2f), down ? 0.5f : 1.5f, {0, down ? 0 : 1});
    g.setGradientFill(juce::ColourGradient(p.key(down ? 0.86 : 0.99), cap.getTopLeft(), p.key(0.88), cap.getBottomLeft(), false));
    g.fillPath(capPath);
    g.setColour(juce::Colours::black.withAlpha(0.12f));
    g.drawRoundedRectangle(cap.reduced(0.4f), 5.0f, 0.8f);

    if (down && holdMatters(shiftAtPress)) {
        // Hold ring: traced around the bezel as the second fills.
        juce::Path ring;
        ring.addRoundedRectangle(bezel.expanded(4.0f), 10.0f);
        const float length = ring.getLength();
        juce::Path traced;
        juce::PathFlatteningIterator iterator(ring);
        float travelled = 0.0f;
        bool started = false;
        while (iterator.next() && travelled < length * progress()) {
            if (!started) {
                traced.startNewSubPath(iterator.x1, iterator.y1);
                started = true;
            }
            traced.lineTo(iterator.x2, iterator.y2);
            travelled += juce::Point<float>(iterator.x1, iterator.y1).getDistanceFrom({iterator.x2, iterator.y2});
        }
        g.setColour(shiftAtPress ? theme::ledRed : glow);
        g.strokePath(traced, juce::PathStrokeType(3.0f, juce::PathStrokeType::curved, juce::PathStrokeType::rounded));
    }
}

} // namespace evp
