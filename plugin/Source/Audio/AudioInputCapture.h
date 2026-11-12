#pragma once
#include "CaptureBuffer.h"
#include "CoreAudioInput.h"

namespace evp {

/// One "Audio in" choice: a device input, mono or a stereo pair.
struct CaptureSource {
    /// CoreAudio device UID: stable across reboots and renames.
    juce::String device;
    int firstChannel = 0;
    /// 1 or 2; 0 = capture off.
    int numChannels = 0;

    bool isOff() const { return numChannels == 0 || device.isEmpty(); }
    /// "uid|first|count", as stored in the Live set and the settings file.
    juce::String toString() const;
    static CaptureSource fromString(const juce::String& text);
    bool operator==(const CaptureSource&) const = default;
};

/// Brings the EVIL PET's audio into the track while the plug-in is loaded, the way Overbridge streams
/// a device. The PET has no USB audio, so this reads the audio-interface input it is cabled to as a
/// second client of that device, at the device's own rate and buffer size, and resamples into the
/// host rate.
class AudioInputCapture final : private CoreAudioInput::Sink {
public:
    struct Choice {
        CaptureSource source;
        juce::String label;
    };

    /// Every stereo pair and mono input of every input device. Message thread.
    static std::vector<Choice> choices();
    /// Opens `source`, or stops capturing for "off". Message thread. Returns an error, or empty.
    juce::String select(const CaptureSource& source);
    const CaptureSource& source() const { return current; }
    bool isActive() const { return input.isOpen(); }
    /// "44.1 kHz, 23.9 ms", or why capture isn't running. Message thread.
    juce::String status() const;

    /// Host rate and largest block, before streaming. Any thread.
    void prepare(double hostRate, int hostBlock);
    /// Audio thread. Fills channels 0 and 1 of `out`; false = silence (priming or underrun).
    bool read(juce::AudioBuffer<float>& out, int numFrames) { return buffer.pull(out, numFrames); }
    /// Latency the capture adds, in host frames (0 when off).
    int latencyFrames() const;
    /// Highest level since the last call, for the signal light.
    float takePeak() { return peak.exchange(0.0f); }

    /// The source last picked in any instance, so a new instance starts capturing straight away.
    static CaptureSource remembered();
    static void remember(const CaptureSource& source);

private:
    void updateTarget();
    void received(const float* const* channels, int numChannels, int numFrames) override;
    void rateChanged(double sampleRate) override;

    CaptureBuffer buffer;
    CaptureSource current;
    juce::String error;
    std::atomic<float> peak {0.0f};
    std::atomic<double> sourceRate {0.0}, hostRate {0.0};
    std::atomic<int> sourceBlock {0}, hostBlock {0};
    /// Last, so it closes (and stops calling back) before the buffer goes.
    CoreAudioInput input;
};

} // namespace evp
