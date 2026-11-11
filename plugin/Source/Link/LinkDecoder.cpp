#include "LinkDecoder.h"
#include "LinkProtocol.h"

namespace evp::link {
namespace {

bool matches(const juce::OSCMessage& message, const char* address, const char* types) {
    if (message.getAddressPattern().toString() != address || message.size() != (int) strlen(types))
        return false;
    for (int i = 0; i < message.size(); ++i) {
        const auto& argument = message[i];
        const bool ok = (types[i] == 'i' && argument.isInt32()) || (types[i] == 's' && argument.isString())
                     || (types[i] == 'f' && argument.isFloat32()) || (types[i] == 'b' && argument.isBlob());
        if (!ok)
            return false;
    }
    return true;
}

Decoded only(Decoded::Kind kind) {
    Decoded decoded;
    decoded.kind = kind;
    return decoded;
}

Origin origin(const juce::String& text) {
    if (text == "app") return Origin::app;
    if (text == "hardware") return Origin::hardware;
    return Origin::unknown;
}

LedKind led(const juce::String& text) {
    if (text == "primary") return LedKind::primary;
    if (text == "secondary") return LedKind::secondary;
    if (text == "both") return LedKind::both;
    if (text == "lfo") return LedKind::lfo;
    return LedKind::none;
}

KeyIndicator indicator(const juce::String& text) {
    if (text == "confirmedOn") return KeyIndicator::confirmedOn;
    if (text == "confirmedOff") return KeyIndicator::confirmedOff;
    if (text == "unconfirmedOn") return KeyIndicator::unconfirmedOn;
    if (text == "unconfirmedOff") return KeyIndicator::unconfirmedOff;
    return KeyIndicator::unknown;
}

HardwareStatus hardware(const juce::String& text) {
    if (text == "connected") return HardwareStatus::connected;
    if (text == "unverified") return HardwareStatus::unverified;
    return HardwareStatus::disconnected;
}

Decoded decodeKnob(const juce::OSCMessage& m, PanelModel& model) {
    const int index = m[0].getInt32();
    if (!juce::isPositiveAndBelow(index, (int) model.knobs.size()))
        return {};
    auto& knob = model.knobs[(size_t) index];
    knob.activeId = m[1].getString();
    knob.otherId = m[2].getString();
    knob.position = juce::jlimit(0, 127, m[3].getInt32());
    knob.activeText = m[4].getString();
    knob.otherText = m[5].getString();
    knob.led = led(m[6].getString());
    knob.ledLevel = juce::jlimit(0.0f, 1.0f, m[7].getFloat32());
    knob.origin = origin(m[8].getString());
    return only(Decoded::Kind::panel);
}

Decoded decodePanel(const juce::OSCMessage& m, PanelModel& model) {
    model.hardware = hardware(m[0].getString());
    model.shift = m[1].getInt32() != 0;
    model.lfoSelection = juce::jlimit(1, 3, m[2].getInt32());
    model.hardwareLfoSeen = juce::jlimit(0, 3, m[3].getInt32());
    model.canUndo = m[4].getInt32() != 0;
    model.program = juce::jlimit(1, 128, m[5].getInt32());
    model.status = m[6].getString();
    return only(Decoded::Kind::panel);
}

Decoded decodeKeyState(const juce::OSCMessage& m, PanelModel& model) {
    const auto name = m[0].getString();
    LevelKeyState* target = name == "record" ? &model.record : name == "bypass" ? &model.bypass
                          : name == "play" ? &model.play : nullptr;
    if (target == nullptr)
        return {};
    target->indicator = indicator(m[1].getString());
    target->mark = m[2].getString();
    return only(Decoded::Kind::panel);
}

Decoded decodeOled(const juce::OSCMessage& m, PanelModel& model) {
    const auto& blob = m[0].getBlob();
    if (blob.getSize() != model.oled.size())
        return {};
    std::memcpy(model.oled.data(), blob.getData(), model.oled.size());
    return only(Decoded::Kind::panel);
}

} // namespace

Decoded decode(const juce::OSCMessage& m, PanelModel& model) {
    if (matches(m, hello, "s"))
        return only(Decoded::Kind::hello);
    if (matches(m, bye, ""))
        return only(Decoded::Kind::bye);
    if (matches(m, param, "sis")) {
        auto decoded = only(Decoded::Kind::parameter);
        decoded.id = m[0].getString();
        decoded.value = juce::jlimit(0, 127, m[1].getInt32());
        return decoded;
    }
    if (matches(m, knob, "ississsfs"))
        return decodeKnob(m, model);
    if (matches(m, panel, "siiiiis"))
        return decodePanel(m, model);
    if (matches(m, keyState, "sss"))
        return decodeKeyState(m, model);
    if (matches(m, oled, "b"))
        return decodeOled(m, model);
    if (matches(m, card, "ss")) {
        model.cardState = m[0].getString();
        model.cardDetail = m[1].getString();
        return only(Decoded::Kind::panel);
    }
    return {};
}

} // namespace evp::link
