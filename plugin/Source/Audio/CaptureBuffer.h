#pragma once
#include <juce_audio_basics/juce_audio_basics.h>
#include <atomic>

namespace evp {

/// Carries captured audio from the input device's thread to the plug-in's audio thread: one writer,
/// one reader, no locks. The two sides tick on different clocks, so the reader resamples by
/// sourceRate / hostRate and trims that ratio to hold the queue at its target fill. Running dry or
/// over-full re-primes the queue (one short gap) instead of drifting into a permanent click.
class CaptureBuffer {
public:
    static constexpr int capacity = 1 << 16;

    /// Rates of the capture device and the host. Either thread.
    void setRates(double sourceRate, double hostRate);
    /// Source frames to keep queued: the latency this buffer adds.
    void setTargetFill(int frames) { target = juce::jlimit(1, capacity / 4, frames); }
    int targetFill() const { return target.load(); }
    /// Drops everything and waits for the target fill again. Either thread.
    void restart() { restartRequested = true; }

    /// Writer thread. A single channel is copied to both sides; frames that don't fit are dropped.
    void push(const float* const* channels, int numChannels, int numFrames);
    /// Reader thread. Fills `numFrames` of channels 0 and 1 of `out` (which needs two channels);
    /// returns false when it output silence while priming or after an underrun.
    bool pull(juce::AudioBuffer<float>& out, int numFrames);

    int queued() const { return fifo.getNumReady(); }

private:
    static constexpr int chunk = 512;
    static constexpr double maxRatio = 8.0;

    /// Copies `frames` queued frames into `scratch` without consuming them.
    void peek(int frames);

    juce::AbstractFifo fifo {capacity};
    juce::AudioBuffer<float> ring {2, capacity};
    juce::AudioBuffer<float> scratch {2, (int) (chunk * maxRatio) + 16};
    juce::LagrangeInterpolator interpolators[2];
    std::atomic<double> baseRatio {1.0};
    std::atomic<int> target {1024};
    std::atomic<bool> restartRequested {false};
    bool priming = true;
    double smoothedFill = 0.0;
};

} // namespace evp
