#include "DirectMidiOutput.h"

namespace evp {

void DirectMidiOutput::select(const juce::String& identifier) {
    output.reset();
    outputId = identifier;
    if (identifier.isNotEmpty())
        output = juce::MidiOutput::openDevice(identifier);
}

void DirectMidiOutput::controller(int cc, int value) {
    if (output)
        output->sendMessageNow(juce::MidiMessage::controllerEvent(channel, cc, value));
}

void DirectMidiOutput::programChange(int program) {
    if (output)
        output->sendMessageNow(juce::MidiMessage::programChange(channel, program));
}

void DirectMidiOutput::note(int number, bool on) {
    if (!output)
        return;
    output->sendMessageNow(on ? juce::MidiMessage::noteOn(channel, number, (juce::uint8) 100)
                              : juce::MidiMessage::noteOff(channel, number));
}

void DirectMidiOutput::panic() {
    if (!output)
        return;
    output->sendMessageNow(juce::MidiMessage::allNotesOff(channel));
    output->sendMessageNow(juce::MidiMessage::allSoundOff(channel));
}

} // namespace evp
