#pragma once
#include "PanelComponent.h"
#include "Plugin/PluginProcessor.h"

namespace evp {

/// Plug-in window: a slim link bar over the front panel, like the app's tab bar over its Panel tab.
/// Linked, the bar shows the link; unlinked, it offers the fallback MIDI output and channel.
class PluginEditor final : public juce::AudioProcessorEditor, private juce::ChangeListener {
public:
    explicit PluginEditor(EvilPetProcessor& processor);
    ~PluginEditor() override;

    void paint(juce::Graphics& g) override;
    void resized() override;

private:
    void changeListenerCallback(juce::ChangeBroadcaster*) override;
    void refreshBar();
    void reloadPorts();

    EvilPetProcessor& pet;
    PanelComponent panel;
    juce::Label linkLabel;
    juce::ComboBox ports, channels;
    juce::TextButton openApp {"Open EVIL PET Studio"}, recall {"Recall set values"}, panicButton {"Panic"};
};

} // namespace evp
