#include "PanelComponent.h"

namespace evp {

PanelComponent::PanelComponent(PanelActions& panelActions) : actions(panelActions) {}

void PanelComponent::setModel(const PanelModel& newModel) {
    model = newModel;
    repaint();
}

void PanelComponent::paint(juce::Graphics& g) {
    g.fillAll(juce::Colour(0xfff6b0b3));
    g.setColour(juce::Colours::black);
    g.drawText(model.linked ? "LINKED" : "NOT LINKED", getLocalBounds(), juce::Justification::centred);
}

} // namespace evp
