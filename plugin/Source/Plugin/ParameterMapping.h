#pragma once
#include "Registry/Registry.h"

namespace evp {

/// Raw CC value (0–127) for a plug-in parameter's plain value: a choice index maps to the
/// option's send value, a toggle to 0 / 127, a continuous value is the CC itself.
int rawValue(const Definition& definition, float plainValue);

/// The plug-in parameter's plain value for a raw CC value, the inverse of `rawValue`. A discrete
/// value picks the option whose send value is nearest; a toggle is on above 63 (the PET's rule).
float plainValue(const Definition& definition, int raw);

/// Index of `id` in `definitions`, or -1.
int definitionIndex(const juce::String& id);

} // namespace evp
