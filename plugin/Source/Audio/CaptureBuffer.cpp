#include "CaptureBuffer.h"

namespace evp {
namespace {

// Clock drift between two devices is well under 0.1 %; the trim only has to outrun that.
constexpr double maxTrim = 0.005;
constexpr double trimGain = 0.005;
constexpr double fillSmoothing = 0.02;
constexpr int interpolatorLookahead = 4;

} // namespace

void CaptureBuffer::setRates(double sourceRate, double hostRate) {
    if (sourceRate > 0.0 && hostRate > 0.0)
        baseRatio = juce::jlimit(1.0 / maxRatio, maxRatio / 2.0, sourceRate / hostRate);
}

void CaptureBuffer::push(const float* const* channels, int numChannels, int numFrames) {
    if (numChannels <= 0 || numFrames <= 0)
        return;
    int start1, size1, start2, size2;
    fifo.prepareToWrite(numFrames, start1, size1, start2, size2);
    for (int ch = 0; ch < 2; ++ch) {
        const float* source = channels[juce::jmin(ch, numChannels - 1)];
        if (size1 > 0)
            ring.copyFrom(ch, start1, source, size1);
        if (size2 > 0)
            ring.copyFrom(ch, start2, source + size1, size2);
    }
    fifo.finishedWrite(size1 + size2);
}

void CaptureBuffer::peek(int frames) {
    int start1, size1, start2, size2;
    fifo.prepareToRead(frames, start1, size1, start2, size2);
    for (int ch = 0; ch < 2; ++ch) {
        if (size1 > 0)
            scratch.copyFrom(ch, 0, ring, ch, start1, size1);
        if (size2 > 0)
            scratch.copyFrom(ch, size1, ring, ch, start2, size2);
    }
}

bool CaptureBuffer::pull(juce::AudioBuffer<float>& out, int numFrames) {
    jassert(out.getNumChannels() >= 2);
    const int goal = target.load();
    if (restartRequested.exchange(false)) {
        fifo.finishedRead(fifo.getNumReady());
        priming = true;
    }
    // Over-full (the reader stalled, or the writer runs fast): drop the oldest audio down to the goal.
    if (!priming && fifo.getNumReady() > 3 * goal + chunk)
        fifo.finishedRead(fifo.getNumReady() - goal);
    if (priming) {
        if (fifo.getNumReady() < goal) {
            out.clear(0, numFrames);
            return false;
        }
        fifo.finishedRead(fifo.getNumReady() - goal);
        priming = false;
        smoothedFill = goal;
        for (auto& interpolator : interpolators)
            interpolator.reset();
    }
    for (int done = 0; done < numFrames;) {
        const int frames = juce::jmin(chunk, numFrames - done);
        smoothedFill += fillSmoothing * (fifo.getNumReady() - smoothedFill);
        // Too full → read a little faster; too empty → a little slower.
        const double trim = juce::jlimit(-maxTrim, maxTrim, trimGain * (smoothedFill - goal) / goal);
        const double ratio = baseRatio.load() * (1.0 + trim);
        const int needed = (int) std::ceil(frames * ratio) + interpolatorLookahead;
        if (fifo.getNumReady() < needed) {
            out.clear(done, numFrames - done);
            priming = true;
            return false;
        }
        peek(needed);
        int used = 0;
        for (int ch = 0; ch < 2; ++ch)
            used = interpolators[ch].process(ratio, scratch.getReadPointer(ch), out.getWritePointer(ch, done), frames, needed, 0);
        fifo.finishedRead(used);
        done += frames;
    }
    return true;
}

} // namespace evp
