#include "PanelText.h"

namespace evp::text {

float width(const juce::Font& font, const juce::String& text) {
    return juce::GlyphArrangement::getStringWidth(font, text);
}

void drawLegend(juce::Graphics& g, const juce::String& primary, const juce::String& secondary, bool highlightSecondary,
                float centreX, float top, const Palette& palette) {
    const auto primaryFont = fonts::legend(18.0f);
    const auto secondaryFont = fonts::legend(14.0f, false);
    const float primaryWidth = width(primaryFont, primary);
    const float total = primaryWidth + width(secondaryFont, secondary);
    const float left = centreX - total / 2.0f;
    // Shared baseline: the smaller secondary sits on the name's baseline, as in a SwiftUI Text concat.
    const float baseline = top + legendHeight - 5.0f;
    g.setFont(primaryFont);
    g.setColour(highlightSecondary ? palette.ink.withAlpha(0.45f) : palette.ink);
    g.drawSingleLineText(primary, juce::roundToInt(left), juce::roundToInt(baseline));
    g.setFont(secondaryFont);
    g.setColour(highlightSecondary ? palette.printed(theme::ledRed) : palette.ink.withAlpha(0.8f));
    g.drawSingleLineText(secondary, juce::roundToInt(left + primaryWidth), juce::roundToInt(baseline));
}

void drawFitted(juce::Graphics& g, const juce::String& text, juce::Font font, float centreX, float top, float height,
                float maxWidth) {
    const float natural = width(font, text);
    if (natural > maxWidth)
        font.setHeight(font.getHeight() * juce::jmax(0.6f, maxWidth / natural));
    g.setFont(font);
    g.drawText(text, juce::Rectangle<float>(maxWidth, height).withCentre({centreX, top + height / 2.0f}),
               juce::Justification::centred, false);
}

} // namespace evp::text
