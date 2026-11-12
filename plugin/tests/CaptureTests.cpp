#include "Audio/AudioInputCapture.h"
#include "Audio/CaptureBuffer.h"

namespace evp {
namespace {

/// Feeds a rising ramp (value = frame index) so continuity is easy to check on the far side.
struct RampWriter {
    float next = 0.0f;

    void write(CaptureBuffer& buffer, int frames, int channels = 2) {
        std::vector<float> left((size_t) frames), right((size_t) frames);
        for (int i = 0; i < frames; ++i) {
            left[(size_t) i] = next;
            right[(size_t) i] = -next;
            next += 1.0f;
        }
        const float* data[] = {left.data(), right.data()};
        buffer.push(data, channels, frames);
    }
};

class CaptureBufferTests final : public juce::UnitTest {
public:
    CaptureBufferTests() : UnitTest("CaptureBuffer", "EvilPet") {}

    void runTest() override {
        juce::AudioBuffer<float> out(2, 512);

        beginTest("silence until the target fill is queued");
        {
            CaptureBuffer buffer;
            buffer.setTargetFill(1000);
            RampWriter ramp;
            ramp.write(buffer, 900);
            expect(!buffer.pull(out, 256));
            expectEquals(out.getMagnitude(0, 256), 0.0f);
            ramp.write(buffer, 900);
            expect(buffer.pull(out, 256));
        }

        beginTest("same rates: the stream comes out continuous, in order");
        {
            CaptureBuffer buffer;
            buffer.setTargetFill(600);
            RampWriter ramp;
            ramp.write(buffer, 1200);
            float previous = -1.0f;
            float worstStep = 0.0f;
            for (int block = 0; block < 50; ++block) {
                ramp.write(buffer, 256);
                expect(buffer.pull(out, 256));
                for (int i = block == 0 ? 8 : 0; i < 256; ++i) {
                    const float value = out.getSample(0, i);
                    if (previous >= 0.0f)
                        worstStep = juce::jmax(worstStep, std::abs(value - previous - 1.0f));
                    previous = value;
                }
            }
            expectLessThan(worstStep, 0.02f);
            expectWithinAbsoluteError(out.getSample(1, 100), -out.getSample(0, 100), 0.001f);
        }

        beginTest("a mono input feeds both channels");
        {
            CaptureBuffer buffer;
            buffer.setTargetFill(256);
            RampWriter ramp;
            ramp.write(buffer, 1024, 1);
            expect(buffer.pull(out, 128));
            expectEquals(out.getSample(1, 64), out.getSample(0, 64));
        }

        beginTest("48 kHz into 44.1 kHz, and a source clock 0.05 % fast, both settle without underruns");
        for (const double sourceRate : {48000.0, 44122.05}) {
            CaptureBuffer buffer;
            buffer.setRates(sourceRate, 44100.0);
            buffer.setTargetFill(1500);
            RampWriter ramp;
            double owed = 0.0;
            int underruns = 0;
            for (int block = 0; block < 4000; ++block) {
                owed += 512.0 * sourceRate / 44100.0;
                const int frames = (int) owed;
                owed -= frames;
                ramp.write(buffer, frames);
                if (!buffer.pull(out, 512) && block > 10)
                    ++underruns;
            }
            expectEquals(underruns, 0);
            expectLessThan(buffer.queued(), 3 * 1500);
        }

        beginTest("an over-full queue drops back to the target");
        {
            CaptureBuffer buffer;
            buffer.setTargetFill(500);
            RampWriter ramp;
            ramp.write(buffer, 600);
            expect(buffer.pull(out, 64));
            ramp.write(buffer, 20000);
            expect(buffer.pull(out, 64));
            expectLessThan(buffer.queued(), 600);
        }
    }
};

class CaptureSourceTests final : public juce::UnitTest {
public:
    CaptureSourceTests() : UnitTest("CaptureSource", "EvilPet") {}

    void runTest() override {
        beginTest("a source round-trips through the saved text");
        const CaptureSource pair {"Fireface UCX II (24081234)", 6, 2};
        expect(CaptureSource::fromString(pair.toString()) == pair);
        beginTest("off is empty text, and junk reads as off");
        expect(CaptureSource {}.toString().isEmpty());
        expect(CaptureSource::fromString("").isOff());
        expect(CaptureSource::fromString("UCX|x").isOff());
    }
};

CaptureBufferTests captureBufferTests;
CaptureSourceTests captureSourceTests;

} // namespace
} // namespace evp
