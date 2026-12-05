#pragma once
#include "Model/PanelModel.h"
#include <functional>

namespace evp {

/// Raw CC value of a parameter id, as the plug-in currently holds it.
using RawValueLookup = std::function<int(const juce::String& id)>;

/// Fills the knobs of `model` from the plug-in's own parameters, for when EVIL PET Studio is not
/// running: positions and plain values only (no modulation, origins or key states, which only the
/// app knows). Uses `model.shift` and `model.lfoSelection` to pick each knob's layer.
void fillLocalKnobs(PanelModel& model, const RawValueLookup& rawValue);

/// The parameter a knob addresses on a layer, resolving the LFO SPEED knob through the LFO selection.
juce::String knobParameter(size_t knobIndex, bool shift, int lfoSelection);

} // namespace evp
