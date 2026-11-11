#include "GlassLed.h"

namespace evp::leds {
namespace {

/// Below this a LED reads as off: no glow, so dark LEDs stay dark.
constexpr float glowThreshold = 0.15f;
const juce::Colour glassBlue {0xff438bff};
const juce::Colour glassRed {0xffff426b};

juce::Rectangle<float> square(juce::Point<float> centre, float size) {
    return juce::Rectangle<float>(size, size).withCentre(centre);
}

juce::Path circle(juce::Point<float> centre, float size) {
    juce::Path path;
    path.addEllipse(square(centre, size));
    return path;
}

void fillRadial(juce::Graphics& g, juce::Rectangle<float> clip, juce::Point<float> from, float radius,
                juce::Colour inner, juce::Colour outer) {
    g.setGradientFill(juce::ColourGradient(inner, from, outer, from.translated(radius, 0.0f), true));
    g.fillEllipse(clip);
}

/// One light inside the marble: full at its centre, gone at 0.66 × the diameter.
void fillLight(juce::Graphics& g, juce::Rectangle<float> bounds, juce::Colour colour, float x, float y) {
    const auto at = bounds.getRelativePoint(x, y);
    fillRadial(g, bounds, at, bounds.getWidth() * 0.66f, colour, colour.withAlpha(0.0f));
}

} // namespace

void drawGlow(juce::Graphics& g, const juce::Path& path, juce::Colour colour, float radius, juce::Point<int> offset) {
    if (radius <= 0.5f || colour.getAlpha() == 0)
        return;
    juce::DropShadow(colour, juce::roundToInt(radius * 2.0f), offset).drawForPath(g, path);
}

void drawLens(juce::Graphics& g, juce::Point<float> centre, float size, juce::Colour colour, float level,
              const Palette& palette, bool tintedRim) {
    const auto bounds = square(centre, size);
    if (palette.ledOff) {
        g.setColour(*palette.ledOff);
        g.fillEllipse(bounds);
    } else {
        if (level > glowThreshold)
            drawGlow(g, circle(centre, size), colour.withAlpha(0.75f * level), size * (0.25f + 0.3f * level));
        g.setColour(juce::Colour::greyLevel(0.14f));
        g.fillEllipse(bounds);
        g.setColour(colour.withMultipliedAlpha(level));
        g.fillEllipse(bounds);
        fillRadial(g, bounds, bounds.getRelativePoint(0.4f, 0.35f), size * 0.42f,
                   juce::Colours::white.withAlpha(0.75f * level), juce::Colours::white.withAlpha(0.0f));
        if (tintedRim) {
            g.setColour(colour.withAlpha(0.7f * (1.0f - level)));
            g.drawEllipse(bounds.reduced(0.7f), 1.4f);
        }
    }
    g.setColour(juce::Colours::black.withAlpha(0.35f));
    g.drawEllipse(bounds, 0.6f);
}

void drawGlass(juce::Graphics& g, juce::Point<float> centre, float size, GlassStyle style, const Palette& palette) {
    const auto bounds = square(centre, size);
    if (palette.ledOff) {
        drawLens(g, centre, size, {}, 0.0f, palette);
        return;
    }
    const juce::Colour halo = style == GlassStyle::blue ? glassBlue : style == GlassStyle::red ? glassRed : juce::Colour(0xffa34dde);
    const auto marble = circle(centre, size);
    if (style == GlassStyle::dual) {
        drawGlow(g, marble, glassBlue.withAlpha(0.55f), size * 0.3f, {juce::roundToInt(-size * 0.12f), 0});
        drawGlow(g, marble, glassRed.withAlpha(0.55f), size * 0.3f, {juce::roundToInt(size * 0.12f), 0});
    } else {
        drawGlow(g, marble, halo.withAlpha(0.7f), size * 0.35f);
    }
    g.setColour(halo.withAlpha(0.18f));
    g.fillEllipse(square(centre, size * 1.2f));

    // Body darkening toward the edge (centre, 70 %, edge).
    const std::array<juce::uint32, 3> body = style == GlassStyle::blue ? std::array<juce::uint32, 3> {0xff4a86f0, 0xff2c55b8, 0xff1c2238}
                                           : style == GlassStyle::red  ? std::array<juce::uint32, 3> {0xfff0507a, 0xffb52c4f, 0xff2e1d28}
                                                                       : std::array<juce::uint32, 3> {0xffa949db, 0xff713daa, 0xff272539};
    juce::ColourGradient gradient(juce::Colour(body[0]), centre, juce::Colour(body[2]), centre.translated(size / 2, 0), true);
    gradient.addColour(0.7, juce::Colour(body[1]));
    g.setGradientFill(gradient);
    g.fillEllipse(bounds);

    juce::Graphics::ScopedSaveState clip(g);
    g.reduceClipRegion(marble);
    switch (style) {
        case GlassStyle::blue: fillLight(g, bounds, glassBlue, 0.45f, 0.55f); break;
        case GlassStyle::red: fillLight(g, bounds, glassRed, 0.45f, 0.55f); break;
        case GlassStyle::dual:
            // Off-centre so each side keeps its colour and they mix only in the middle.
            fillLight(g, bounds, glassBlue, 0.2375f, 0.55f);
            fillLight(g, bounds, glassRed, 0.7875f, 0.5125f);
            break;
    }
    const auto gloss = juce::Rectangle<float>(size * 0.65f, size * 0.375f).withCentre(bounds.getRelativePoint(0.35f, 0.2f));
    g.setGradientFill(juce::ColourGradient(juce::Colours::white.withAlpha(0.6f), gloss.getCentre(),
                                           juce::Colours::white.withAlpha(0.0f), gloss.getCentre().translated(gloss.getWidth() / 2, 0), true));
    g.fillEllipse(gloss);
    g.setColour(juce::Colour(0xff67606f));
    g.drawEllipse(bounds, juce::jmax(size * 0.0375f, 0.6f));
    g.setColour(juce::Colours::white.withAlpha(0.23f));
    g.drawEllipse(bounds.reduced(0.5f), juce::jmax(size * 0.019f, 0.4f));
}

} // namespace evp::leds
