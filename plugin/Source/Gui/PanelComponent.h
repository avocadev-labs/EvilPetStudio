#pragma once
#include "EncoderView.h"
#include "FunctionKeyView.h"
#include "Keycap.h"
#include "KnobView.h"
#include "OledView.h"

namespace evp {

/// The EVIL PET front panel, drawn like EVIL PET Studio's Panel tab (PanelView.swift): two rows of
/// six knobs, then RECORD/BYPASS, the four function keys, logo + OLED + encoder, and SHIFT/card/PLAY
/// on the same six columns. Draws only `PanelModel` and reports gestures to `PanelActions`; it
/// holds no device state of its own.
class PanelComponent final : public juce::Component {
public:
    /// Design size of the panel at 1:1 (PanelGrid.width; the height its contents add up to).
    static constexpr int designWidth = 900;
    static constexpr int designHeight = 657;

    explicit PanelComponent(PanelActions& actions);
    void setModel(const PanelModel& model);

    void paint(juce::Graphics& g) override;
    void resized() override;
    void mouseUp(const juce::MouseEvent& event) override;

private:
    const Palette& palette() const { return Palette::forStatus(model.hardware); }
    juce::Point<float> lfoLedCentre(int lfo) const;
    juce::Rectangle<float> undoButton() const;
    juce::Rectangle<float> resyncButton() const;
    void paintDisplayLegends(juce::Graphics& g) const;
    void paintLfoSelectLeds(juce::Graphics& g) const;
    void paintCardSlot(juce::Graphics& g) const;
    void paintResync(juce::Graphics& g) const;
    void paintBottomMargin(juce::Graphics& g) const;

    PanelActions& actions;
    PanelModel model;
    juce::OwnedArray<KnobView> knobs;
    Keycap record, bypass, shift, play;
    FunctionKeyView clear, random, lfoAssign, lfoSelect;
    OledView oled;
    EncoderView encoder;
};

} // namespace evp
