#pragma once
#include "Model/PanelModel.h"
#include <juce_osc/juce_osc.h>
#include <optional>

namespace evp::link {

/// What one app → plug-in message means for the plug-in.
struct Decoded {
    enum class Kind { ignored, hello, bye, panel, parameter };
    Kind kind = Kind::ignored;
    /// For `parameter`: the parameter id and its raw CC value.
    juce::String id;
    int value = 0;
};

/// Applies one app → plug-in message to `model` and says what it was. Malformed messages
/// (wrong argument count or types, out-of-range indices) change nothing and return `ignored`.
Decoded decode(const juce::OSCMessage& message, PanelModel& model);

} // namespace evp::link
