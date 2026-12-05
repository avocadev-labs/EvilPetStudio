#include "Link/LinkDecoder.h"
#include "Link/LinkProtocol.h"
#include "Plugin/LocalPanel.h"
#include "Plugin/ParameterMapping.h"
#include <juce_osc/juce_osc.h>

namespace evp {
namespace {

juce::OSCMessage message(const char* address, std::initializer_list<juce::OSCArgument> arguments) {
    juce::OSCMessage m {juce::OSCAddressPattern(address)};
    for (const auto& argument : arguments)
        m.addArgument(argument);
    return m;
}

class ParameterMappingTests final : public juce::UnitTest {
public:
    ParameterMappingTests() : UnitTest("ParameterMapping", "EvilPet") {}

    void runTest() override {
        const auto& saturatorType = definitions[(size_t) definitionIndex("saturatorType")];
        beginTest("a discrete choice sends its band's value and round-trips");
        expectEquals(rawValue(saturatorType, 2.0f), 54);
        expectEquals(plainValue(saturatorType, 54), 2.0f);
        beginTest("a raw value inside a band picks the nearest option");
        expectEquals(plainValue(saturatorType, 60), 2.0f);
        expectEquals(plainValue(saturatorType, 127), 6.0f);
        beginTest("toggles follow the PET's > 63 rule");
        const auto& record = definitions[(size_t) definitionIndex("recordEnable")];
        expectEquals(plainValue(record, 63), 0.0f);
        expectEquals(plainValue(record, 64), 1.0f);
        expectEquals(rawValue(record, 1.0f), 127);
        beginTest("continuous values clamp to 0–127");
        const auto& position = definitions[(size_t) definitionIndex("position")];
        expectEquals(plainValue(position, 300), 127.0f);
        expectEquals(definitionIndex("radioTune"), -1);
    }
};

class LinkDecoderTests final : public juce::UnitTest {
public:
    LinkDecoderTests() : UnitTest("LinkDecoder", "EvilPet") {}

    void runTest() override {
        PanelModel model;
        beginTest("param messages carry the id and a clamped value");
        auto decoded = link::decode(message(link::param, {juce::String("pitch"), 200, juce::String("app")}), model);
        expect(decoded.kind == link::Decoded::Kind::parameter);
        expectEquals(decoded.id, juce::String("pitch"));
        expectEquals(decoded.value, 127);

        beginTest("knob messages fill the knob");
        decoded = link::decode(message(link::knob, {3, juce::String("grains"), juce::String("shape"), 90,
                                                    juce::String("+83"), juce::String("/90%"), juce::String("both"),
                                                    0.5f, juce::String("hardware")}), model);
        expect(decoded.kind == link::Decoded::Kind::panel);
        expectEquals(model.knobs[3].position, 90);
        expect(model.knobs[3].led == LedKind::both);
        expect(model.knobs[3].origin == Origin::hardware);

        beginTest("an out-of-range knob index is ignored");
        decoded = link::decode(message(link::knob, {12, juce::String("a"), juce::String("b"), 1, juce::String(),
                                                    juce::String(), juce::String("none"), 0.0f, juce::String("app")}), model);
        expect(decoded.kind == link::Decoded::Kind::ignored);

        beginTest("wrong argument types are ignored");
        decoded = link::decode(message(link::param, {juce::String("pitch"), juce::String("x"), juce::String("app")}), model);
        expect(decoded.kind == link::Decoded::Kind::ignored);

        beginTest("panel and key state");
        link::decode(message(link::panel, {juce::String("connected"), 1, 2, 0, 1, 5, juce::String("RANDOM")}), model);
        expect(model.shift && model.canUndo);
        expectEquals(model.lfoSelection, 2);
        expectEquals(model.program, 5);
        link::decode(message(link::keyState, {juce::String("play"), juce::String("unconfirmedOn"), juce::String("sent")}), model);
        expect(model.play.indicator == KeyIndicator::unconfirmedOn);

        beginTest("OLED blob sets pixels MSB first");
        juce::MemoryBlock pixels(1024, true);
        static_cast<std::uint8_t*>(pixels.getData())[0] = 0x80;
        link::decode(message(link::oled, {pixels}), model);
        expect(model.oledPixel(0, 0));
        expect(!model.oledPixel(1, 0));
        beginTest("a short OLED blob is ignored");
        decoded = link::decode(message(link::oled, {juce::MemoryBlock(10, true)}), model);
        expect(decoded.kind == link::Decoded::Kind::ignored);
    }
};

class LocalPanelTests final : public juce::UnitTest {
public:
    LocalPanelTests() : UnitTest("LocalPanel", "EvilPet") {}

    void runTest() override {
        beginTest("the LFO SPEED knob follows the LFO selection and SHIFT");
        expectEquals(knobParameter(11, false, 2), juce::String("lfo2Speed"));
        expectEquals(knobParameter(11, true, 3), juce::String("lfo3Type"));
        expectEquals(knobParameter(0, true, 1), juce::String("spread"));

        beginTest("local knobs show plain values and the other layer with a slash");
        PanelModel model;
        fillLocalKnobs(model, [](const juce::String& id) { return id == "position" ? 42 : 10; });
        expectEquals(model.knobs[0].position, 42);
        expectEquals(model.knobs[0].otherText, juce::String("/10"));
    }
};

ParameterMappingTests parameterMappingTests;
LinkDecoderTests linkDecoderTests;
LocalPanelTests localPanelTests;

} // namespace
} // namespace evp

int main() {
    juce::UnitTestRunner runner;
    runner.setAssertOnFailure(false);
    runner.runTestsInCategory("EvilPet");
    int failures = 0;
    for (int i = 0; i < runner.getNumResults(); ++i)
        failures += runner.getResult(i)->failures;
    std::printf("%s: %d failure(s)\n", failures == 0 ? "PASS" : "FAIL", failures);
    return failures == 0 ? 0 : 1;
}
