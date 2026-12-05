#include "ParameterMapping.h"
#include <cstdlib>

namespace evp {

int rawValue(const Definition& definition, float plainValue) {
    const int value = juce::roundToInt(plainValue);
    if (!definition.values.empty())
        return definition.values[(size_t) juce::jlimit(0, (int) definition.values.size() - 1, value)];
    if (definition.toggle)
        return value != 0 ? 127 : 0;
    return juce::jlimit(0, 127, value);
}

float plainValue(const Definition& definition, int raw) {
    if (!definition.values.empty()) {
        size_t best = 0;
        for (size_t i = 1; i < definition.values.size(); ++i)
            if (std::abs(definition.values[i] - raw) < std::abs(definition.values[best] - raw))
                best = i;
        return (float) best;
    }
    if (definition.toggle)
        return raw > 63 ? 1.0f : 0.0f;
    return (float) juce::jlimit(0, 127, raw);
}

int definitionIndex(const juce::String& id) {
    for (size_t i = 0; i < definitions.size(); ++i)
        if (id == definitions[i].id)
            return (int) i;
    return -1;
}

} // namespace evp
