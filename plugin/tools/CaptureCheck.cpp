// Opens a real interface input through AudioInputCapture, pulls it like a host would and reports
// level, underruns and whether the device's rate or buffer size moved (they must not: Live shares them).
//   CaptureCheck                          list the inputs
//   CaptureCheck <device UID> <first> <count> [seconds]
#include "Audio/AudioInputCapture.h"

namespace {

struct DeviceSettings {
    double rate = 0.0;
    int block = 0;
    bool operator==(const DeviceSettings& other) const {
        return juce::exactlyEqual(rate, other.rate) && block == other.block;
    }
};

DeviceSettings readSettings(const juce::String& uid) {
    return {evp::CoreAudioInput::nominalRate(uid), evp::CoreAudioInput::bufferFrames(uid)};
}

int run(const juce::StringArray& args) {
    evp::AudioInputCapture capture;
    if (args.size() < 3) {
        for (const auto& choice : evp::AudioInputCapture::choices())
            std::printf("%s|%d|%d  %s\n", choice.source.device.toRawUTF8(), choice.source.firstChannel,
                        choice.source.numChannels, choice.label.toRawUTF8());
        return 0;
    }
    const evp::CaptureSource source {args[0], args[1].getIntValue(), args[2].getIntValue()};
    const double seconds = args.size() > 3 ? args[3].getDoubleValue() : 3.0;
    const auto before = readSettings(source.device);
    constexpr int hostBlock = 512;
    capture.prepare(before.rate, hostBlock);
    if (const auto error = capture.select(source); error.isNotEmpty()) {
        std::printf("FAIL open: %s\n", error.toRawUTF8());
        return 1;
    }
    juce::AudioBuffer<float> block(2, hostBlock);
    const int blocks = (int) (seconds * before.rate / hostBlock);
    int underruns = 0;
    float peak = 0.0f;
    const auto start = juce::Time::getMillisecondCounterHiRes();
    for (int i = 0; i < blocks; ++i) {
        // Pace like a host: block i is due at i * blockDuration.
        const double due = start + 1000.0 * (i + 1) * hostBlock / before.rate;
        while (juce::Time::getMillisecondCounterHiRes() < due)
            juce::Thread::sleep(1);
        if (!capture.read(block, hostBlock) && i > 20)
            ++underruns;
        peak = juce::jmax(peak, capture.takePeak());
    }
    const auto status = capture.status();
    capture.select({});
    const auto after = readSettings(source.device);
    const bool unchanged = before == after;
    std::printf("status: %s\npeak: %.1f dBFS\nunderruns after priming: %d\ndevice %.0f Hz / %d -> %.0f Hz / %d (%s)\n",
                status.toRawUTF8(), juce::Decibels::gainToDecibels(peak), underruns, before.rate, before.block, after.rate,
                after.block, unchanged ? "unchanged" : "CHANGED");
    return underruns == 0 && unchanged ? 0 : 1;
}

} // namespace

int main(int argc, char* argv[]) {
    juce::StringArray args;
    for (int i = 1; i < argc; ++i)
        args.add(juce::String::fromUTF8(argv[i]));
    return run(args);
}
