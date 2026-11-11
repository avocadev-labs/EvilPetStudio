#include "LocalPanel.h"
#include "Model/PanelLayout.h"
#include "ParameterMapping.h"

namespace evp {
namespace {

juce::String plainText(const juce::String& id, int raw) {
    const int index = definitionIndex(id);
    if (index < 0)
        return juce::String(raw);
    const auto& definition = definitions[(size_t) index];
    if (!definition.choices.isEmpty())
        return definition.choices[juce::roundToInt(plainValue(definition, raw))];
    return juce::String(raw);
}

} // namespace

juce::String knobParameter(size_t knobIndex, bool shift, int lfoSelection) {
    const auto& slot = knobSlots[knobIndex];
    if (const char* id = shift ? slot.shiftId : slot.primaryId)
        return id;
    const auto lfo = juce::String(juce::jlimit(1, 3, lfoSelection));
    return "lfo" + lfo + (shift ? "Type" : "Speed");
}

void fillLocalKnobs(PanelModel& model, const RawValueLookup& rawValue) {
    for (size_t i = 0; i < knobSlots.size(); ++i) {
        auto& knob = model.knobs[i];
        knob.activeId = knobParameter(i, model.shift, model.lfoSelection);
        knob.otherId = knobParameter(i, !model.shift, model.lfoSelection);
        const int active = rawValue(knob.activeId);
        knob.position = active;
        knob.activeText = plainText(knob.activeId, active);
        knob.otherText = (model.shift ? "" : "/") + plainText(knob.otherId, rawValue(knob.otherId));
        knob.led = knobSlots[i].id == lfoSpeedSlotId ? LedKind::lfo : LedKind::none;
        knob.ledLevel = (float) active / 127.0f;
        knob.origin = Origin::unknown;
    }
}

} // namespace evp
