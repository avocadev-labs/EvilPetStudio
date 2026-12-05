#pragma once
#include "Palette.h"
#include <functional>

namespace evp {

/// The software OLED (PixelScreen + OLEDView in the app): 128 × 64 cyan pixels on black glass at
/// 2.125×, with a faint glow and a grey bezel. Shows exactly the frame the app composed; a click
/// asks the app for the next screen mode.
class OledView final : public juce::Component {
public:
    static constexpr int pixelsWide = 128;
    static constexpr int pixelsHigh = 64;
    static constexpr float width = 272.0f;
    static constexpr float height = 136.0f;

    explicit OledView(std::function<void()> onClick);

    void update(const PanelModel& model, const Palette& palette);
    void paint(juce::Graphics& g) override;
    void mouseUp(const juce::MouseEvent& event) override;

private:
    std::function<void()> onClick;
    std::array<std::uint8_t, 1024> pixels {};
    const Palette* palette = &Palette::connected;
};

} // namespace evp
