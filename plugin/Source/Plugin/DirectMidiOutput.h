#pragma once
#include <juce_audio_devices/juce_audio_devices.h>

namespace evp {

/// Fallback MIDI output used only while EVIL PET Studio is not running. With the app linked the
/// app owns the PET's MIDI port, so the plug-in never sends there itself (no double writers).
class DirectMidiOutput {
public:
    /// Opens `identifier` (empty = none). Message thread only.
    void select(const juce::String& identifier);
    const juce::String& identifier() const { return outputId; }
    bool isOpen() const { return output != nullptr; }

    void setChannel(int newChannel) { channel = juce::jlimit(1, 16, newChannel); }
    int getChannel() const { return channel; }

    void controller(int cc, int value);
    void programChange(int program);
    void note(int number, bool on);
    /// All Notes Off + All Sound Off.
    void panic();

private:
    std::unique_ptr<juce::MidiOutput> output;
    juce::String outputId;
    int channel = 1;
};

} // namespace evp
