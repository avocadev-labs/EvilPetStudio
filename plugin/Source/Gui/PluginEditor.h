#pragma once
#include "PanelComponent.h"
#include "Plugin/PluginProcessor.h"

namespace evp {

/// Plug-in window: a slim link bar over the front panel, like the app's tab bar over its Panel tab.
/// Linked, the bar shows the link; unlinked, it offers the fallback MIDI output and channel.
/// A second row picks the interface input the PET's audio is captured from, with a signal light.
class PluginEditor final : public juce::AudioProcessorEditor, private juce::ChangeListener, private juce::Timer {
public:
    explicit PluginEditor(EvilPetProcessor& processor);
    ~PluginEditor() override;

    void paint(juce::Graphics& g) override;
    void resized() override;

private:
    void changeListenerCallback(juce::ChangeBroadcaster*) override;
    void refreshBar();
    void reloadPorts();
    void reloadAudioInputs();
    /// Decays the signal light and refreshes the capture status.
    void timerCallback() override;

    EvilPetProcessor& pet;
    PanelComponent panel;
    juce::Label linkLabel, audioLabel, audioStatus;
    juce::ComboBox ports, channels, audioInputs;
    std::vector<CaptureSource> audioSources;
    juce::Rectangle<int> signalLight;
    float signal = 0.0f;
    juce::TextButton openApp {"Open EVIL PET Studio"}, recall {"Recall set values"}, panicButton {"Panic"};
};

} // namespace evp
