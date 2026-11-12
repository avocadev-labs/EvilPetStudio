#pragma once
#include "Audio/AudioInputCapture.h"
#include "DirectMidiOutput.h"
#include "Link/LinkClient.h"
#include "Model/PanelActions.h"
#include "Registry/Registry.h"
#include <juce_audio_utils/juce_audio_utils.h>

namespace evp {

/// EVIL PET Studio as a VST3: a remote front panel for the app. Linked, every gesture and every
/// host-automated parameter goes to the app, which owns the PET's MIDI port, and the panel shows
/// the app's state. Unlinked, it falls back to sending CCs to a chosen MIDI output itself.
/// With an "Audio in" chosen, the track carries the PET's audio from that interface input, like
/// Overbridge; with it off, the track's own input passes through untouched.
class EvilPetProcessor final : public juce::AudioProcessor,
                               public PanelActions,
                               private LinkClient::Listener,
                               private juce::Timer {
public:
    EvilPetProcessor();
    ~EvilPetProcessor() override;

    juce::AudioProcessorValueTreeState state;
    /// What the editor draws. Message thread only.
    PanelModel model;
    /// Fires on the message thread whenever `model` changed.
    juce::ChangeBroadcaster panelChanged;
    DirectMidiOutput direct;
    AudioInputCapture capture;

    bool isLinked() const { return link.isLinked(); }
    /// Captures `source` into the track (off = pass-through), remembers it for new instances and
    /// reports the new latency to the host. Message thread.
    void selectAudioInput(const CaptureSource& source);
    /// Sends the values stored in the Live set (as last loaded) to the app or the fallback output.
    void recallSetValues();
    bool hasRecallValues() const { return !recallValues.empty(); }
    void panic();

    // PanelActions
    void changeParameter(const juce::String& id, int value) override;
    void resetParameter(const juce::String& id) override;
    void pressKey(PanelKey key, bool down) override;
    void pressFunction(FunctionKey key, PressKind kind) override;
    void selectLfo(int lfo) override;
    void turnEncoder(int steps) override;
    void loadProgram() override;
    void cycleOledMode() override;
    void undo() override;
    void resyncKeys() override;
    void openApp() override;

    // AudioProcessor
    const juce::String getName() const override { return "Evil Pet Studio"; }
    void prepareToPlay(double sampleRate, int maximumBlock) override;
    void releaseResources() override {}
    bool isBusesLayoutSupported(const BusesLayout& layouts) const override;
    void processBlock(juce::AudioBuffer<float>& audio, juce::MidiBuffer& midi) override;
    bool acceptsMidi() const override { return false; }
    bool producesMidi() const override { return false; }
    double getTailLengthSeconds() const override { return 0.0; }
    bool hasEditor() const override { return true; }
    juce::AudioProcessorEditor* createEditor() override;
    int getNumPrograms() override { return 1; }
    int getCurrentProgram() override { return 0; }
    void setCurrentProgram(int) override {}
    const juce::String getProgramName(int) override { return {}; }
    void changeProgramName(int, const juce::String&) override {}
    void getStateInformation(juce::MemoryBlock& destination) override;
    void setStateInformation(const void* data, int size) override;

private:
    static juce::AudioProcessorValueTreeState::ParameterLayout createLayout();
    int rawValue(size_t index) const;
    int rawValue(const juce::String& id) const;
    int presetValue() const;
    /// Makes the current values the "already sent" baseline, so nothing is sent for them.
    void takeBaseline();
    void refreshLocalPanel();
    void sendParameter(size_t index, int raw);

    void linkParameterChanged(const juce::String& id, int value) override;
    void linkPanelChanged() override;
    /// Hardware I/O runs here on the message thread, never in the audio callback.
    void timerCallback() override;

    LinkClient link {model, *this};
    std::vector<int> lastSent;
    int lastPreset = 0;
    bool fallbackBypass = false;
    /// Raw values from the last setStateInformation, for "Recall set values".
    std::vector<int> recallValues;
    std::atomic<bool> restoring {false};
    /// Stereo capture for one block, sized in prepareToPlay.
    juce::AudioBuffer<float> captured;

    JUCE_DECLARE_WEAK_REFERENCEABLE(EvilPetProcessor)
    JUCE_DECLARE_NON_COPYABLE_WITH_LEAK_DETECTOR(EvilPetProcessor)
};

} // namespace evp
