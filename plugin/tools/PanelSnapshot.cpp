// Renders PanelComponent offscreen to PNGs for visual comparison with the app's Panel tab.
// Usage: PanelSnapshot <output-dir>   (writes panel-linked.png and panel-disconnected.png at 2×)
#include "Gui/PanelComponent.h"
#include "Model/PanelLayout.h"
#include <juce_gui_basics/juce_gui_basics.h>

namespace evp {
namespace {

/// Records nothing: the snapshot only draws.
class NoActions final : public PanelActions {
public:
    void changeParameter(const juce::String&, int) override {}
    void resetParameter(const juce::String&) override {}
    void pressKey(PanelKey, bool) override {}
    void pressFunction(FunctionKey, PressKind) override {}
    void selectLfo(int) override {}
    void turnEncoder(int) override {}
    void loadProgram() override {}
    void cycleOledMode() override {}
    void undo() override {}
    void resyncKeys() override {}
    void openApp() override {}
};

/// Text drawn with a small font into the 128 × 64 frame, thresholded to pixels.
void drawOledText(PanelModel& model, std::initializer_list<std::pair<juce::Point<int>, juce::String>> lines) {
    juce::Image image(juce::Image::SingleChannel, 128, 64, true);
    {
        juce::Graphics g(image);
        g.setColour(juce::Colours::white);
        g.setFont(juce::Font(juce::FontOptions("Menlo", 9.0f, juce::Font::bold)));
        for (const auto& [at, text] : lines)
            g.drawSingleLineText(text, at.x, at.y);
        g.drawRect(1, 30, 126, 7);
    }
    model.oled.fill(0);
    for (int y = 0; y < 64; ++y)
        for (int x = 0; x < 128; ++x)
            if (image.getPixelAt(x, y).getAlpha() > 110) {
                const int bit = y * 128 + x;
                model.oled[(size_t) (bit >> 3)] |= (std::uint8_t) (0x80 >> (bit & 7));
            }
}

PanelModel sampleModel() {
    // Values as in the user's screenshot of the app.
    struct Sample { int position; const char* active; const char* other; };
    const Sample samples[12] = {
        {75, "59%", "/72%"}, {111, "+75", "/27%"}, {73, "+14", "/69%"}, {117, "+83", "/90%"},
        {127, "100%", "/98%"}, {64, "0", "/125%"}, {83, "65%", "/44%"}, {97, "76%", "/69%"},
        {30, "24%", "/52%"}, {0, "0%", "/69%"}, {104, "82%", "/42%"}, {119, "94%", "/Envelope Follower"}};
    PanelModel model;
    model.linked = true;
    model.hardware = HardwareStatus::connected;
    for (size_t i = 0; i < 12; ++i) {
        auto& knob = model.knobs[i];
        knob.activeId = knobSlots[i].primaryId != nullptr ? knobSlots[i].primaryId : "lfo1Speed";
        knob.position = samples[i].position;
        knob.activeText = samples[i].active;
        knob.otherText = samples[i].other;
        knob.origin = i % 3 == 0 ? Origin::app : Origin::unknown;
    }
    model.knobs[11].led = LedKind::lfo;
    model.knobs[11].ledLevel = 119.0f / 127.0f;
    model.knobs[1].led = LedKind::primary;
    model.knobs[3].led = LedKind::secondary;
    model.knobs[8].led = LedKind::both;
    model.play = {KeyIndicator::confirmedOn, juce::String::fromUTF8("ON \xe2\x9c\x93")};
    model.record = {KeyIndicator::unconfirmedOff, "OFF?"};
    model.cardState = "CARD CONNECTED";
    model.cardDetail = juce::String::fromUTF8("EVILPET \xc2\xb7 63.9 GB free");
    model.status = "RANDOM: 10 knobs changed (sent).";
    model.canUndo = true;
    drawOledText(model, {{{1, 9}, "PLAY (CC58)"}, {{1, 27}, "OFF"}, {{1, 46}, "CC58=0 APP"}, {{1, 62}, "PC 1          LFO1"}});
    return model;
}

void write(PanelComponent& panel, const juce::File& file) {
    const auto image = panel.createComponentSnapshot(panel.getLocalBounds(), true, 2.0f);
    file.deleteFile();
    juce::FileOutputStream stream(file);
    juce::PNGImageFormat().writeImageToStream(image, stream);
    std::printf("wrote %s\n", file.getFullPathName().toRawUTF8());
}

} // namespace
} // namespace evp

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::printf("usage: PanelSnapshot <output-dir>\n");
        return 1;
    }
    juce::ScopedJuceInitialiser_GUI gui;
    const juce::File directory(juce::String::fromUTF8(argv[1]));
    directory.createDirectory();
    evp::NoActions actions;
    evp::PanelComponent panel(actions);
    auto model = evp::sampleModel();
    panel.setModel(model);
    evp::write(panel, directory.getChildFile("panel-linked.png"));
    model.shift = true;
    panel.setModel(model);
    evp::write(panel, directory.getChildFile("panel-shift.png"));
    model.shift = false;
    model.hardware = evp::HardwareStatus::disconnected;
    model.linked = false;
    panel.setModel(model);
    evp::write(panel, directory.getChildFile("panel-disconnected.png"));
    return 0;
}
