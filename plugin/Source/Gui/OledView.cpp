#include "OledView.h"
#include "GlassLed.h"

namespace evp {

OledView::OledView(std::function<void()> clickHandler) : onClick(std::move(clickHandler)) {}

void OledView::update(const PanelModel& model, const Palette& newPalette) {
    if (pixels == model.oled && palette == &newPalette)
        return;
    pixels = model.oled;
    palette = &newPalette;
    repaint();
}

void OledView::mouseUp(const juce::MouseEvent& event) {
    if (!event.mouseWasDraggedSinceMouseDown())
        onClick();
}

void OledView::paint(juce::Graphics& g) {
    const auto& p = *palette;
    const auto bounds = getLocalBounds().toFloat();
    g.setColour(p.oledBackground);
    g.fillRoundedRectangle(bounds, 3.0f);

    const float cellW = bounds.getWidth() / pixelsWide, cellH = bounds.getHeight() / pixelsHigh;
    juce::Path lit;
    for (int y = 0; y < pixelsHigh; ++y)
        for (int x = 0; x < pixelsWide; ++x) {
            const int bit = y * pixelsWide + x;
            if ((pixels[(size_t) (bit >> 3)] >> (7 - (bit & 7))) & 1)
                lit.addRectangle((float) x * cellW, (float) y * cellH, cellW * 0.92f, cellH * 0.92f);
        }
    if (p.powered())
        leds::drawGlow(g, lit, p.oledText.withAlpha(0.55f), 1.6f);
    g.setColour(p.oledText);
    g.fillPath(lit);

    g.setColour(juce::Colour::greyLevel(0.25f));
    g.drawRoundedRectangle(bounds.reduced(1.5f), 3.0f, 3.0f);
}

} // namespace evp
