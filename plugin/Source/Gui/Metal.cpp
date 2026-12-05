#include "Metal.h"

namespace evp::metal {
namespace {

constexpr int wedges = 120;

} // namespace

void fillAngular(juce::Graphics& g, juce::Rectangle<float> bounds, const std::vector<juce::Colour>& colours) {
    if (colours.size() < 2)
        return;
    const auto centre = bounds.getCentre();
    const float radius = bounds.getWidth() / 2.0f + 0.5f;
    const float segments = (float) (colours.size() - 1);
    juce::Graphics::ScopedSaveState clip(g);
    juce::Path ellipse;
    ellipse.addEllipse(bounds);
    g.reduceClipRegion(ellipse);
    for (int index = 0; index < wedges; ++index) {
        const float t = ((float) index + 0.5f) / (float) wedges;
        const float position = t * segments;
        const auto segment = (size_t) juce::jmin((int) position, (int) segments - 1);
        const auto colour = colours[segment].interpolatedWith(colours[segment + 1], position - (float) segment);
        // JUCE angles run clockwise from 12 o'clock; SwiftUI's start at 3 o'clock.
        const float from = juce::MathConstants<float>::halfPi + juce::MathConstants<float>::twoPi * (float) index / wedges;
        const float to = from + juce::MathConstants<float>::twoPi / wedges + 0.01f;
        juce::Path wedge;
        wedge.addPieSegment(juce::Rectangle<float>(radius * 2, radius * 2).withCentre(centre), from, to, 0.0f);
        g.setColour(colour);
        g.fillPath(wedge);
    }
}

void drawKnurl(juce::Graphics& g, juce::Point<float> centre, float radius, int count, juce::Colour colour, float thickness) {
    g.setColour(colour);
    for (int index = 0; index < count; ++index) {
        const float theta = juce::MathConstants<float>::twoPi * (float) index / (float) count;
        const juce::Point<float> direction {std::cos(theta), std::sin(theta)};
        g.drawLine({centre + direction * (radius * 0.74f), centre + direction * radius}, thickness);
    }
}

} // namespace evp::metal
