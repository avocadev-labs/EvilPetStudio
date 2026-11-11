#pragma once
#include "Model/PanelActions.h"
#include "Model/PanelModel.h"
#include <juce_gui_basics/juce_gui_basics.h>

namespace evp {

/// The EVIL PET front panel, drawn like EVIL PET Studio's Panel tab. Draws only `PanelModel` and
/// reports gestures to `PanelActions`; it holds no device state of its own.
class PanelComponent final : public juce::Component {
public:
    /// Design size of the panel at 1:1 (the app's PanelView width).
    static constexpr int designWidth = 900;
    static constexpr int designHeight = 640;

    explicit PanelComponent(PanelActions& actions);
    void setModel(const PanelModel& model);
    void paint(juce::Graphics& g) override;

private:
    PanelActions& actions;
    PanelModel model;
};

} // namespace evp
