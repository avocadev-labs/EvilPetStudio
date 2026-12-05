#include "Keycap.h"
#include "GlassLed.h"
#include "PanelText.h"

namespace evp {

Keycap::Keycap(juce::String keyTitle, Style capStyle, std::function<void(bool)> pressHandler)
    : title(std::move(keyTitle)), style(capStyle), onPress(std::move(pressHandler)) {}

void Keycap::update(const juce::String& newSubtitle, std::optional<juce::Colour> newLed, const Palette& newPalette) {
    subtitle = newSubtitle;
    led = newLed;
    palette = &newPalette;
    repaint();
}

void Keycap::mouseDown(const juce::MouseEvent&) {
    pressed = true;
    repaint();
    onPress(true);
}

void Keycap::mouseUp(const juce::MouseEvent&) {
    pressed = false;
    repaint();
    onPress(false);
}

void Keycap::paint(juce::Graphics& g) {
    const auto& p = *palette;
    const auto skirt = juce::Rectangle<float>(capWidth, capHeight).withCentre({(float) getWidth() / 2.0f, capHeight / 2.0f});

    // Clear acrylic skirt around the cap.
    juce::Path skirtPath;
    skirtPath.addRoundedRectangle(skirt, 13.0f);
    leds::drawGlow(g, skirtPath, juce::Colours::black.withAlpha(0.3f), 4.0f, {0, 3});
    g.setGradientFill(juce::ColourGradient(juce::Colours::white.withAlpha(0.55f), skirt.getTopLeft(),
                                           juce::Colours::white.withAlpha(0.18f), skirt.getBottomLeft(), false));
    g.fillPath(skirtPath);
    g.setColour(juce::Colours::white.withAlpha(0.75f));
    g.drawRoundedRectangle(skirt.reduced(0.5f), 13.0f, 1.0f);

    // Chunky cap, pushed down while pressed.
    const auto colour = style == Style::record ? p.recordCap : p.keycap();
    const auto cap = skirt.reduced(5.0f).translated(0.0f, pressed ? 2.0f : 0.0f);
    juce::Path capPath;
    capPath.addRoundedRectangle(cap, 11.0f);
    leds::drawGlow(g, capPath, juce::Colours::black.withAlpha(pressed ? 0.12f : 0.3f), pressed ? 1.0f : 3.0f, {0, pressed ? 1 : 3});
    g.setGradientFill(juce::ColourGradient(colour, cap.getTopLeft(), colour.withMultipliedAlpha(0.82f), cap.getBottomLeft(), false));
    g.fillPath(capPath);
    g.setGradientFill(juce::ColourGradient(juce::Colours::white.withAlpha(0.7f), cap.getTopLeft(),
                                           juce::Colours::black.withAlpha(0.18f), cap.getBottomLeft(), false));
    g.drawRoundedRectangle(cap.reduced(0.6f), 11.0f, 1.2f);

    // LED window.
    const auto window = juce::Rectangle<float>(ledSize::keyWindowWidth, ledSize::keyWindowHeight)
                            .withCentre(skirt.getCentre().translated(0.0f, pressed ? -16.0f : -18.0f));
    juce::Path windowPath;
    windowPath.addRoundedRectangle(window, ledSize::keyWindowHeight / 2.0f);
    if (led && p.powered())
        leds::drawGlow(g, windowPath, led->withAlpha(1.0f), 6.0f);
    g.setColour(led ? p.ledOff.value_or(*led) : p.ledOff.value_or(juce::Colour::greyLevel(0.55f)));
    g.fillPath(windowPath);
    g.setColour(juce::Colours::black.withAlpha(0.25f));
    g.strokePath(windowPath, juce::PathStrokeType(0.6f));

    text::drawLegend(g, title, subtitle, false, (float) getWidth() / 2.0f, capHeight + 4.0f, p);
}

} // namespace evp
