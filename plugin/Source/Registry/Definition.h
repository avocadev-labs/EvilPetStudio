#pragma once
#include <juce_core/juce_core.h>
#include <vector>

namespace evp {

/// One manual-documented EVIL PET parameter, generated from the Swift ParameterRegistry.
struct Definition {
    const char* id;
    const char* name;
    int cc;
    /// Raw CC value the parameter starts at.
    int initial;
    /// Option names of a discrete CC, in order; empty for continuous and toggle parameters.
    juce::StringArray choices;
    /// CC value sent for each option in `choices`.
    std::vector<int> values;
    bool toggle;
};

} // namespace evp
