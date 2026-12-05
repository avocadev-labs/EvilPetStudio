#pragma once
#include <juce_gui_basics/juce_gui_basics.h>
#include <vector>

namespace evp::metal {

/// Fills an ellipse with an angular (conic) gradient through `colours`, evenly spaced from
/// 3 o'clock clockwise and back to the first, like SwiftUI's AngularGradient: brushed aluminium.
void fillAngular(juce::Graphics& g, juce::Rectangle<float> bounds, const std::vector<juce::Colour>& colours);

/// Radial grip ridges from 74 % of the radius to the edge (Knurl in KnobView.swift).
void drawKnurl(juce::Graphics& g, juce::Point<float> centre, float radius, int count, juce::Colour colour, float thickness);

} // namespace evp::metal
