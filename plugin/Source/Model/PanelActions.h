#pragma once
#include <juce_core/juce_core.h>

namespace evp {

enum class PanelKey { record, bypass, play, shift };
enum class FunctionKey { clear, random, lfoAssign, lfoSelect };
/// How a function key was pressed (PressKind.swift): SHIFT at key-down, held ≥ 1 s.
enum class PressKind { click, hold, shiftClick, shiftHold };

/// What the panel can ask for. The processor forwards it to EVIL PET Studio when linked, or
/// handles the subset it can do alone (parameters, PLAY note, Program Change) when not.
class PanelActions {
public:
    virtual ~PanelActions() = default;
    /// Sets a parameter (raw CC value 0–127) from a knob gesture.
    virtual void changeParameter(const juce::String& id, int value) = 0;
    /// Double-click: back to the parameter's default.
    virtual void resetParameter(const juce::String& id) = 0;
    /// RECORD / BYPASS / SHIFT act on down; PLAY uses down and up (hold or latch is the app's setting).
    virtual void pressKey(PanelKey key, bool down) = 0;
    virtual void pressFunction(FunctionKey key, PressKind kind) = 0;
    virtual void selectLfo(int lfo) = 0;
    /// Encoder: turn = choose the Program Change, click LOAD = send it.
    virtual void turnEncoder(int steps) = 0;
    virtual void loadProgram() = 0;
    /// Click on the OLED: EDIT → WAVE → FM RADIO.
    virtual void cycleOledMode() = 0;
    virtual void undo() = 0;
    /// RESYNC: forget the PLAY / RECORD / BYPASS assumptions (sends nothing to the PET).
    virtual void resyncKeys() = 0;
    /// Brings the EVIL PET Studio window forward (launches the app when it isn't running).
    virtual void openApp() = 0;
};

} // namespace evp
