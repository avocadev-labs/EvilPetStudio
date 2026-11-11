// Runs the plug-in's real LinkClient against a running EVIL PET Studio and checks that it links,
// receives the panel, and that a set comes back from the app. Used by scripts/e2e_link.sh, which
// runs the app on the virtual EVIL PET: never point this at an app driving the real hardware.
#include "Link/LinkClient.h"
#include "Link/LinkProtocol.h"
#include <juce_events/juce_events.h>

namespace {

struct Recorder final : evp::LinkClient::Listener {
    std::map<juce::String, int> parameters;
    int panelUpdates = 0;
    void linkParameterChanged(const juce::String& id, int value) override { parameters[id] = value; }
    void linkPanelChanged() override { ++panelUpdates; }
};

int failures = 0;

void expect(const char* label, bool ok) {
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += ok ? 0 : 1;
}

void pump(int milliseconds) { juce::MessageManager::getInstance()->runDispatchLoopUntil(milliseconds); }

} // namespace

int main() {
    juce::ScopedJuceInitialiser_GUI juce;
    evp::PanelModel model;
    Recorder recorder;
    {
        evp::LinkClient client(model, recorder);
        expect("LinkClient found a free instance port", client.port() >= evp::link::firstInstancePort);
        pump(1500);
        expect("LinkClient links to the app", client.isLinked() && model.linked);
        expect("received every plug-in parameter", recorder.parameters.size() >= 39);
        expect("knob 0 is POSITION", model.knobs[0].activeId == "position");
        expect("LFO SPEED knob has the LFO LED", model.knobs[11].led == evp::LedKind::lfo);
        expect("card line arrived", model.cardState.isNotEmpty());

        client.send(evp::link::set, {juce::String("pitch"), 99});
        pump(400);
        expect("a set comes back as the app's value", recorder.parameters["pitch"] == 99);
        expect("…and moves the PITCH knob", model.knobs[2].position == 99 && model.knobs[2].origin == evp::Origin::app);

        client.send(evp::link::key, {juce::String("shift"), 1});
        pump(400);
        expect("SHIFT from the plug-in reaches the app", model.shift && model.knobs[0].activeId == "spread");
        client.send(evp::link::key, {juce::String("shift"), 1});
        pump(300);
    }
    pump(300);
    std::printf("%s: %d failure(s)\n", failures == 0 ? "PASS" : "FAIL", failures);
    return failures == 0 ? 0 : 1;
}
