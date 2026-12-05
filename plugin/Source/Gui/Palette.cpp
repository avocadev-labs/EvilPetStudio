#include "Palette.h"

namespace evp {

const Palette Palette::connected {
    juce::Colour(0xfff0aaa9), juce::Colour(0xffe5a2a1), juce::Colour(0xff171717),
    1.0, 1.0, 1.0,
    juce::Colour(0xff050708), juce::Colour(0xff80eefa), juce::Colour(0xffcb3037),
    std::nullopt};

const Palette Palette::disconnected {
    juce::Colour(0xff858585), juce::Colour(0xff7f7f7f), juce::Colour(0xff414141),
    (0x99 / 255.0) / (0xC5 / 255.0), (0x3A / 255.0) / (0x29 / 255.0), (0x9E / 255.0) / (0xE5 / 255.0),
    juce::Colour(0xff171717), juce::Colour(0xff686868), juce::Colour(0xff737373),
    juce::Colour(0xff555555)};

const Palette& Palette::forStatus(HardwareStatus status) {
    return status == HardwareStatus::disconnected ? disconnected : connected;
}

juce::Colour Palette::grey(double white) {
    return juce::Colour::greyLevel((float) juce::jlimit(0.0, 1.0, white));
}

namespace theme {

juce::Colour lfoColour(int lfo) {
    switch (lfo) {
        case 2: return ledRed;
        case 3: return ledPink;
        default: return ledBlue;
    }
}

juce::Colour originColour(Origin origin) {
    switch (origin) {
        case Origin::app: return juce::Colours::orange;
        case Origin::hardware: return juce::Colour(0xff34c759);
        case Origin::unknown: break;
    }
    return juce::Colours::grey.withAlpha(0.5f);
}

std::optional<juce::Colour> keyColour(KeyIndicator indicator) {
    switch (indicator) {
        case KeyIndicator::confirmedOn: return keyGreen;
        case KeyIndicator::confirmedOff: return keyGrey;
        case KeyIndicator::unconfirmedOn:
        case KeyIndicator::unconfirmedOff: return keyAmber;
        case KeyIndicator::unknown: break;
    }
    return std::nullopt;
}

} // namespace theme

namespace fonts {

juce::Font legend(float size, bool heavy) {
    return juce::Font(juce::FontOptions("Avenir Next Condensed", heavy ? "Heavy Italic" : "Medium Italic", size));
}

juce::Font plain(float size, bool bold, bool italic) {
    const char* style = bold ? (italic ? "Heavy Italic" : "Bold") : (italic ? "Italic" : "Regular");
    return juce::Font(juce::FontOptions("Avenir Next", style, size));
}

juce::Font mono(float size, bool bold) {
    return juce::Font(juce::FontOptions("Menlo", bold ? "Bold" : "Regular", size));
}

} // namespace fonts
} // namespace evp
