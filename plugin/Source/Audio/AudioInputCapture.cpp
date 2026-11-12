#include "AudioInputCapture.h"
#include <juce_data_structures/juce_data_structures.h>

namespace evp {
namespace {

// Covers the device and host blocks arriving out of phase within one I/O cycle.
constexpr int safetyFrames = 32;
constexpr const char* rememberedKey = "audioIn";

juce::PropertiesFile::Options settingsOptions() {
    juce::PropertiesFile::Options options;
    options.applicationName = "Evil Pet Studio VST3";
    options.folderName = "Evil Pet Studio";
    options.filenameSuffix = ".settings";
    options.osxLibrarySubFolder = "Application Support";
    return options;
}

} // namespace

juce::String CaptureSource::toString() const {
    return isOff() ? juce::String() : device + "|" + juce::String(firstChannel) + "|" + juce::String(numChannels);
}

CaptureSource CaptureSource::fromString(const juce::String& text) {
    const auto parts = juce::StringArray::fromTokens(text, "|", "");
    if (parts.size() != 3)
        return {};
    return {parts[0], juce::jmax(0, parts[1].getIntValue()), juce::jlimit(0, 2, parts[2].getIntValue())};
}

std::vector<AudioInputCapture::Choice> AudioInputCapture::choices() {
    std::vector<Choice> result;
    for (const auto& device : CoreAudioInput::inputDevices()) {
        const auto& inputs = device.inputs;
        for (int first = 0; first + 1 < inputs.size(); first += 2)
            result.push_back({{device.uid, first, 2}, device.name + " - " + inputs[first] + " + " + inputs[first + 1]});
        for (int channel = 0; channel < inputs.size(); ++channel)
            result.push_back({{device.uid, channel, 1}, device.name + " - " + inputs[channel] + " (mono)"});
    }
    return result;
}

juce::String AudioInputCapture::select(const CaptureSource& source) {
    input.close();
    current = source;
    error.clear();
    if (source.isOff())
        return {};
    sourceRate = CoreAudioInput::nominalRate(source.device);
    sourceBlock = CoreAudioInput::bufferFrames(source.device);
    updateTarget();
    buffer.restart();
    error = input.open(source.device, source.firstChannel, source.numChannels, *this);
    return error;
}

juce::String AudioInputCapture::status() const {
    if (error.isNotEmpty())
        return "Audio in: " + error;
    if (!isActive())
        return "Off: the track's own input passes through";
    const double ms = hostRate.load() > 0.0 ? 1000.0 * latencyFrames() / hostRate.load() : 0.0;
    return juce::String(sourceRate.load() / 1000.0, 1) + " kHz, " + juce::String(ms, 1) + " ms";
}

void AudioInputCapture::prepare(double newHostRate, int newHostBlock) {
    hostRate = newHostRate;
    hostBlock = newHostBlock;
    updateTarget();
    buffer.restart();
}

void AudioInputCapture::updateTarget() {
    const double source = sourceRate.load();
    const double host = hostRate.load() > 0.0 ? hostRate.load() : source;
    if (source <= 0.0)
        return;
    buffer.setRates(source, host);
    buffer.setTargetFill(sourceBlock.load() + (int) std::ceil(hostBlock.load() * source / host) + safetyFrames);
}

int AudioInputCapture::latencyFrames() const {
    const double source = sourceRate.load();
    if (!isActive() || source <= 0.0 || hostRate.load() <= 0.0)
        return 0;
    return juce::roundToInt(buffer.targetFill() * hostRate.load() / source);
}

void AudioInputCapture::received(const float* const* channels, int numChannels, int numFrames) {
    buffer.push(channels, numChannels, numFrames);
    float level = 0.0f;
    for (int ch = 0; ch < numChannels; ++ch) {
        const auto range = juce::FloatVectorOperations::findMinAndMax(channels[ch], numFrames);
        level = juce::jmax(level, -range.getStart(), range.getEnd());
    }
    // A lost update between this and takePeak only drops one meter frame.
    if (level > peak.load())
        peak = level;
}

void AudioInputCapture::rateChanged(double sampleRate) {
    if (sampleRate <= 0.0)
        return;
    sourceRate = sampleRate;
    updateTarget();
    buffer.restart();
}

CaptureSource AudioInputCapture::remembered() {
    juce::PropertiesFile settings(settingsOptions());
    return CaptureSource::fromString(settings.getValue(rememberedKey));
}

void AudioInputCapture::remember(const CaptureSource& source) {
    juce::PropertiesFile settings(settingsOptions());
    settings.setValue(rememberedKey, source.toString());
    settings.saveIfNeeded();
}

} // namespace evp
