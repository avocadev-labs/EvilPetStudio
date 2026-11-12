#pragma once
#include <juce_core/juce_core.h>
#include <CoreAudio/CoreAudio.h>
#include <atomic>

namespace evp {

/// A minimal HAL input reader: one IOProc on one device, found by its UID. It never sets the
/// device's rate or buffer size and never builds an aggregate device. juce::AudioIODeviceType is
/// not used here: on a Mac with an aggregate device (the user's "UCX2 Live") its createDevice picked
/// up the aggregate and crashed on a null clock UID (JUCE 9) — fatal inside Live's process.
class CoreAudioInput {
public:
    /// Receives audio on the HAL's real-time thread, and rate changes on a HAL notification thread.
    struct Sink {
        virtual ~Sink() = default;
        virtual void received(const float* const* channels, int numChannels, int numFrames) = 0;
        virtual void rateChanged(double sampleRate) = 0;
    };

    struct DeviceInfo {
        juce::String uid, name;
        juce::StringArray inputs;
    };

    ~CoreAudioInput() { close(); }

    /// Every device with input channels, with a name per input channel.
    static std::vector<DeviceInfo> inputDevices();
    static double nominalRate(const juce::String& uid);
    static int bufferFrames(const juce::String& uid);

    /// Starts delivering `numChannels` (1 or 2) inputs from `firstChannel` to `sink`. Returns an error, or empty.
    juce::String open(const juce::String& uid, int firstChannel, int numChannels, Sink& sink);
    void close();
    bool isOpen() const { return procId != nullptr; }

private:
    static OSStatus ioProc(AudioObjectID, const AudioTimeStamp*, const AudioBufferList* input, const AudioTimeStamp*,
                           AudioBufferList*, const AudioTimeStamp*, void* self);
    static OSStatus rateListener(AudioObjectID, UInt32, const AudioObjectPropertyAddress*, void* self);
    void deliver(const AudioBufferList& input);

    static constexpr int maxFrames = 8192;

    AudioObjectID device = kAudioObjectUnknown;
    AudioDeviceIOProcID procId = nullptr;
    Sink* sink = nullptr;
    int first = 0, count = 0;
    /// De-interleaved copies of the chosen channels, preallocated for the real-time thread.
    juce::HeapBlock<float> left {maxFrames}, right {maxFrames};
};

} // namespace evp
