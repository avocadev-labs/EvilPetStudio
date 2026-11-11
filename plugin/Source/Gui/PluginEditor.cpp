#include "PluginEditor.h"

namespace evp {
namespace {

constexpr int barHeight = 34;
constexpr int margin = 12;
const juce::Colour barColour {0xff1e1e20};

} // namespace

PluginEditor::PluginEditor(EvilPetProcessor& owner)
    : AudioProcessorEditor(owner), pet(owner), panel(owner) {
    for (auto* child : std::initializer_list<juce::Component*> {&panel, &linkLabel, &ports, &channels, &openApp, &recall, &panicButton})
        addAndMakeVisible(child);
    linkLabel.setFont(juce::FontOptions(12.0f, juce::Font::bold));
    for (int channel = 1; channel <= 16; ++channel)
        channels.addItem("Channel " + juce::String(channel), channel);
    channels.onChange = [this] { pet.direct.setChannel(channels.getSelectedId()); };
    ports.onChange = [this] {
        const auto devices = juce::MidiOutput::getAvailableDevices();
        const int index = ports.getSelectedId() - 2;
        pet.direct.select(juce::isPositiveAndBelow(index, devices.size()) ? devices[index].identifier : juce::String());
    };
    openApp.onClick = [this] { pet.openApp(); };
    recall.onClick = [this] { pet.recallSetValues(); };
    recall.setTooltip("Send the values saved in this Live set to the EVIL PET (performance toggles excluded).");
    panicButton.onClick = [this] { pet.panic(); };
    pet.panelChanged.addChangeListener(this);
    reloadPorts();
    refreshBar();
    panel.setModel(pet.model);
    setResizable(true, true);
    setResizeLimits(PanelComponent::designWidth / 2 + 2 * margin, PanelComponent::designHeight / 2 + barHeight + 2 * margin,
                    PanelComponent::designWidth * 2, PanelComponent::designHeight * 2);
    if (auto* constrainer = getConstrainer())
        constrainer->setFixedAspectRatio((double) (PanelComponent::designWidth + 2 * margin)
                                         / (PanelComponent::designHeight + barHeight + 2 * margin));
    setSize(PanelComponent::designWidth + 2 * margin, PanelComponent::designHeight + barHeight + 2 * margin);
}

PluginEditor::~PluginEditor() { pet.panelChanged.removeChangeListener(this); }

void PluginEditor::changeListenerCallback(juce::ChangeBroadcaster*) {
    refreshBar();
    panel.setModel(pet.model);
}

void PluginEditor::refreshBar() {
    const bool linked = pet.isLinked();
    linkLabel.setText(linked ? juce::String::fromUTF8("\xe2\x97\x8f  LINKED TO EVIL PET Studio")
                             : juce::String::fromUTF8("\xe2\x97\x8b  EVIL PET Studio not running \xe2\x80\x94 direct MIDI"),
                      juce::dontSendNotification);
    linkLabel.setColour(juce::Label::textColourId, linked ? juce::Colour(0xff4cd964) : juce::Colour(0xffff9f0a));
    ports.setVisible(!linked);
    channels.setVisible(!linked);
    panicButton.setVisible(!linked);
    recall.setEnabled(pet.hasRecallValues());
    openApp.setButtonText(linked ? "Show in EVIL PET Studio" : "Open EVIL PET Studio");
    resized();
}

void PluginEditor::reloadPorts() {
    ports.clear(juce::dontSendNotification);
    ports.addItem("MIDI output: none", 1);
    int selected = 1, id = 2;
    for (const auto& device : juce::MidiOutput::getAvailableDevices()) {
        ports.addItem(device.name, id);
        if (device.identifier == pet.direct.identifier())
            selected = id;
        ++id;
    }
    ports.setSelectedId(selected, juce::dontSendNotification);
    channels.setSelectedId(pet.direct.getChannel(), juce::dontSendNotification);
}

void PluginEditor::paint(juce::Graphics& g) {
    g.fillAll(juce::Colour(0xff2a2a2c));
    g.setColour(barColour);
    g.fillRect(getLocalBounds().removeFromTop(barHeight));
}

void PluginEditor::resized() {
    auto bounds = getLocalBounds();
    auto bar = bounds.removeFromTop(barHeight).reduced(8, 5);
    if (panicButton.isVisible())
        panicButton.setBounds(bar.removeFromRight(60));
    recall.setBounds(bar.removeFromRight(130));
    bar.removeFromRight(4);
    openApp.setBounds(bar.removeFromRight(170));
    linkLabel.setBounds(bar.removeFromLeft(300));
    if (ports.isVisible()) {
        channels.setBounds(bar.removeFromRight(110).reduced(2, 0));
        ports.setBounds(bar.reduced(2, 0));
    }
    // Uniform scale, like the app's PanelPage: the panel keeps its 1:1 proportions.
    const auto area = bounds.reduced(margin).toFloat();
    const auto design = juce::Point<float>((float) PanelComponent::designWidth, (float) PanelComponent::designHeight);
    const float scale = juce::jmin(area.getWidth() / design.x, area.getHeight() / design.y);
    panel.setBounds(0, 0, PanelComponent::designWidth, PanelComponent::designHeight);
    panel.setTransform(juce::AffineTransform::scale(scale).translated(area.getX() + (area.getWidth() - design.x * scale) / 2.0f,
                                                                       area.getY() + (area.getHeight() - design.y * scale) / 2.0f));
}

} // namespace evp
